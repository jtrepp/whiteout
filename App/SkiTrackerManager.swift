import Combine
import CoreLocation
import CoreMotion
import Foundation
import HealthKit
import SkiTrackerKit
import WatchConnectivity

@MainActor
final class SkiAppStore: NSObject, ObservableObject {
    let isDemo: Bool
    @Published var resortMap: SkiResortMap?
    @Published var isTracking = false
    @Published var liveState: SkiActivityState = .idle
    @Published var dutyCycleMode: DutyCycleMode = .coarseLiftOrIdle
    @Published var liveVerticalFeet: Double = 0
    @Published var liveRunCount: Int = 0
    @Published var liveSpeedMPH: Double = 0
    @Published var liveMaxSpeedMPH: Double = 0
    @Published var currentOrLastLabel = "Ready to ski"
    // Only the open segment. Closed segments retain their own activity and geometry.
    @Published var liveTrack: [SkiCoordinate] = []
    @Published var watchHeartRate: Double?
    @Published var watchActiveCalories: Double?
    @Published var watchConnected = false
    @Published var statusMessage: String?

    @Published var sessions: [SkiSessionSummary] = []
    @Published var selectedSessionID: UUID?
    @Published var morningCheck: MorningCheckSnapshot?
    @Published var isLoadingMorningCheck = false

    @Published var miniHealthSyncEnabled: Bool {
        didSet {
            guard !isDemo else { return }
            UserDefaults.standard.set(miniHealthSyncEnabled, forKey: Self.syncEnabledKey)
        }
    }

    private static let syncEnabledKey = "whiteout.miniHealthSyncEnabled"
    private let locationManager = CLLocationManager()
    private let altimeter = CMAltimeter()
    private let healthStore = HKHealthStore()
    private var fsm: SkiStateMachine?
    private var latestRelativeBaro: Double?
    private var watchHRSamples: [SkiHeartRateSample] = []

    init(isDemo: Bool = false) {
        self.isDemo = isDemo
        // Opt-in ONLY: defaults to false so nothing is uploaded unless you enable sync.
        self.miniHealthSyncEnabled = !isDemo && UserDefaults.standard.bool(forKey: Self.syncEnabledKey)
        super.init()
        loadResortMap()
        if isDemo {
            sessions = [DemoDay.session(map: resortMap)]
            morningCheck = DemoDay.conditions
            startSkiDay()
            return
        }
        locationManager.delegate = self
        locationManager.activityType = .otherNavigation
        locationManager.pausesLocationUpdatesAutomatically = false
        loadSessions()
        setupWatchConnectivity()
    }

    var selectedSession: SkiSessionSummary? {
        if let id = selectedSessionID {
            return sessions.first(where: { $0.id == id })
        }
        return sessions.first
    }

    var mapSegments: [SkiSegment] {
        if !isTracking { return selectedSession?.segments ?? [] }
        if isDemo, let day = sessions.first {
            return Array(day.segments.prefix(2 * liveRunCount - 1))
        }
        return fsm?.segments ?? []
    }

    private func loadResortMap() {
        do {
            resortMap = try SkiResortMap.loadBundledStevensPass()
        } catch {
            statusMessage = "Map load error: \(error.localizedDescription)"
        }
    }

    // MARK: - First-Class iPhone-Only Tracking

    func startSkiDay() {
        guard !isTracking else { return }
        statusMessage = nil
        if isDemo {
            liveState = .run
            liveVerticalFeet = 8_420
            liveRunCount = 11
            liveSpeedMPH = 31.4
            liveMaxSpeedMPH = 42.8
            currentOrLastLabel = "Broadway"
            if let run = sessions.first?.runs[liveRunCount - 1] {
                liveTrack = Array(run.coordinates.prefix(max(2, run.coordinates.count * 4 / 5)))
            }
            isTracking = true
            return
        }
        let matcher = resortMap.map { SkiMapMatcher(map: $0) }
        fsm = SkiStateMachine(matcher: matcher)
        liveState = .idle
        dutyCycleMode = .coarseLiftOrIdle
        liveVerticalFeet = 0
        liveRunCount = 0
        liveSpeedMPH = 0
        liveMaxSpeedMPH = 0
        liveTrack = []
        watchHRSamples = []
        watchActiveCalories = nil
        latestRelativeBaro = nil
        currentOrLastLabel = "Day started"
        isTracking = true

        locationManager.requestWhenInUseAuthorization()
        applyDutyCycle(.coarseLiftOrIdle)
        locationManager.allowsBackgroundLocationUpdates = true
        locationManager.startUpdatingLocation()

        if CMAltimeter.isRelativeAltitudeAvailable() {
            altimeter.startRelativeAltitudeUpdates(to: .main) { [weak self] data, _ in
                guard let self, let data else { return }
                Task { @MainActor in
                    self.latestRelativeBaro = data.relativeAltitude.doubleValue
                }
            }
        }
    }

    func stopSkiDay() {
        guard isTracking else { return }
        isTracking = false
        liveState = .idle
        liveSpeedMPH = 0
        liveTrack = []
        currentOrLastLabel = "Day complete"
        if isDemo { return }
        locationManager.stopUpdatingLocation()
        locationManager.allowsBackgroundLocationUpdates = false
        altimeter.stopRelativeAltitudeUpdates()

        guard let fsm else { return }
        let summary = fsm.finishSession(
            resortName: resortMap?.metadata.resort ?? "Stevens Pass",
            heartRateSamples: watchHRSamples,
            activeCalories: watchActiveCalories,
            recordedWithWatch: !watchHRSamples.isEmpty
        )
        self.fsm = nil
        liveVerticalFeet = summary.totalVerticalFeet
        liveRunCount = summary.runCount
        liveMaxSpeedMPH = summary.maxSpeedMPH
        dutyCycleMode = .coarseLiftOrIdle

        sessions.insert(summary, at: 0)
        selectedSessionID = summary.id
        saveSessions()
        _ = writeGPXFile(for: summary)
        statusMessage = "Ski day saved to History."

        Task {
            await saveToLocalAppleHealth(summary)
            if miniHealthSyncEnabled {
                await syncToMini(summary)
            }
        }
    }

    private func applyDutyCycle(_ mode: DutyCycleMode) {
        dutyCycleMode = mode
        switch mode {
        case .highAccuracyRun:
            locationManager.desiredAccuracy = kCLLocationAccuracyBest
            locationManager.distanceFilter = 5
        case .coarseLiftOrIdle:
            locationManager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
            locationManager.distanceFilter = 25
        }
    }

    // MARK: - Morning Check

    func refreshMorningCheck() async {
        guard !isLoadingMorningCheck else { return }
        isLoadingMorningCheck = true
        defer { isLoadingMorningCheck = false }
        if isDemo, let sample = DemoDay.conditions {
            // Demo mode stays offline so screenshots and demos are reproducible.
            morningCheck = sample
            return
        }
        var snapshot = await MorningCheckFeeds.fetchSnapshot()
        guard !Task.isCancelled else { return }
        morningCheck = snapshot
    }

    // MARK: - GPX Import & Replay

    func importAndReplayGPX(from url: URL) {
        guard !isDemo else { return }
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            let result = try SkiReplayHarness.replayGPX(data, map: resortMap)
            sessions.insert(result.summary, at: 0)
            selectedSessionID = result.summary.id
            saveSessions()
            statusMessage = "Replayed GPX: \(result.summary.runCount) runs, \(result.summary.liftCount) lifts, \(Int(result.summary.totalVerticalFeet)) ft."
        } catch {
            statusMessage = "GPX import failed: \(error.localizedDescription)"
        }
    }

    func writeGPXFile(for session: SkiSessionSummary) -> URL? {
        let gpx = GPXCodec.exportGPX(session: session)
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        let url = dir?.appendingPathComponent("whiteout-\(session.id.uuidString.prefix(8)).gpx")
        if let url {
            try? Data(gpx.utf8).write(to: url)
        }
        return url
    }

    // MARK: - Local Apple Health & Opt-In Workout Sync

    private func saveToLocalAppleHealth(_ session: SkiSessionSummary) async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let distType = HKQuantityType(.distanceDownhillSnowSports)
        let energyType = HKQuantityType(.activeEnergyBurned)
        let share: Set<HKSampleType> = [HKObjectType.workoutType(), distType, energyType]
        do {
            try await healthStore.requestAuthorization(toShare: share, read: [])
            let config = HKWorkoutConfiguration()
            config.activityType = .downhillSkiing
            config.locationType = .outdoor
            let builder = HKWorkoutBuilder(healthStore: healthStore, configuration: config, device: .local())
            try await builder.beginCollection(at: session.startedAt)
            if session.totalDownhillDistanceMeters > 0 {
                let sample = HKQuantitySample(
                    type: distType,
                    quantity: HKQuantity(unit: .meter(), doubleValue: session.totalDownhillDistanceMeters),
                    start: session.startedAt,
                    end: session.endedAt
                )
                try await builder.addSamples([sample])
            }
            try await builder.endCollection(at: session.endedAt)
            _ = try await builder.finishWorkout()
        } catch {
            // Non-fatal in simulator or when Health permission isn't granted
        }
    }

    func syncToMini(_ session: SkiSessionSummary) async {
        guard !isDemo else { return }
        let cfg = HAESkiSyncConfig(isEnabled: miniHealthSyncEnabled)
        do {
            let didUpload = try await HAESkiSync.upload(session: session, config: cfg)
            statusMessage = didUpload ? "Synced ski day to your workout server." : "Workout server sync is off."
        } catch {
            statusMessage = "Workout server sync error: \(error.localizedDescription)"
        }
    }

    // MARK: - Persistence

    private var sessionsFileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ski_sessions.json")
    }

    private func loadSessions() {
        guard let data = try? Data(contentsOf: sessionsFileURL),
              let decoded = try? JSONDecoder().decode([SkiSessionSummary].self, from: data) else { return }
        sessions = decoded
        selectedSessionID = decoded.first?.id
    }

    private func saveSessions() {
        guard let data = try? JSONEncoder().encode(sessions) else { return }
        try? data.write(to: sessionsFileURL)
    }

    // MARK: - Optional WatchConnectivity

    private func setupWatchConnectivity() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }
}

extension SkiAppStore: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor in
            guard self.isTracking, let fsm = self.fsm else { return }
            for loc in locations {
                let sample = SkiTelemetrySample(
                    timestamp: loc.timestamp,
                    latitude: loc.coordinate.latitude,
                    longitude: loc.coordinate.longitude,
                    altitudeMeters: loc.altitude,
                    relativeBaroMeters: self.latestRelativeBaro,
                    speedMetersPerSecond: max(0, loc.speed),
                    horizontalAccuracy: loc.horizontalAccuracy
                )
                let previousCount = fsm.allSamples.count
                let newState = fsm.ingest(sample)
                guard fsm.allSamples.count > previousCount else { continue }
                if fsm.dutyCycleMode != self.dutyCycleMode {
                    self.applyDutyCycle(fsm.dutyCycleMode)
                }
                if newState != self.liveState {
                    self.liveTrack = []
                    self.currentOrLastLabel = newState == .idle ? "Taking a break" : "Stevens Pass"
                }
                self.liveState = newState
                self.liveVerticalFeet = fsm.currentVerticalMeters * 3.28084
                self.liveRunCount = fsm.currentRunCount
                let mph = max(0, loc.speed) * 2.236936
                self.liveSpeedMPH = mph
                if newState == .run && mph > self.liveMaxSpeedMPH {
                    self.liveMaxSpeedMPH = mph
                }
                if newState == .idle {
                    if let name = fsm.segments.last?.matchedName {
                        self.currentOrLastLabel = "Last · \(name)"
                    }
                } else {
                    self.liveTrack.append(sample.coordinate)
                    let match = newState == .run
                        ? fsm.matcher?.nearestRun(to: sample.coordinate)
                        : fsm.matcher?.nearestLift(to: sample.coordinate)
                    if let name = match?.feature.name, !name.hasPrefix("Unnamed") {
                        self.currentOrLastLabel = name
                    }
                }
            }
        }
    }
}

extension SkiAppStore: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in
            self.watchConnected = activationState == .activated && session.isReachable
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in self.watchConnected = session.isReachable }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {
        Task { @MainActor in self.watchConnected = false }
    }
    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        Task { @MainActor in self.watchConnected = false }
        session.activate()
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        Task { @MainActor in
            if let cmd = userInfo["command"] as? String {
                if cmd == "start" { self.startSkiDay() }
                if cmd == "stop" { self.stopSkiDay() }
            }
            if let hr = userInfo["heartRate"] as? Double, hr > 0 {
                self.watchHeartRate = hr
                self.watchHRSamples.append(SkiHeartRateSample(timestamp: Date(), bpm: hr))
            }
            if let kcal = userInfo["activeCalories"] as? Double {
                self.watchActiveCalories = kcal
            }
        }
    }
}

// MARK: - In-memory screenshot data (-demo-day only)

private enum DemoDay {
    // The feed models expose Codable but not public memberwise initializers.
    static let conditions = try? JSONDecoder().decode(MorningCheckSnapshot.self, from: Data("""
    {
      "fetchedAt": 0, "errors": [],
      "snotel": {"stationId":"791:WA:SNTL", "latestDate":"2026-01-15",
                 "snowDepthInches":64, "snowDepth24hDeltaInches":7, "tempF":25},
      "nws": {"currentTempF":26, "windSpeedMPH":12, "snowfallNext24hInches":4.5,
              "snowfallNext48hInches":9, "snowLevelFeet":2600, "fetchedAt":0},
      "nwac": {"zoneName":"Stevens Pass", "upperDanger":3, "middleDanger":2, "lowerDanger":2,
               "bottomLine":"Fresh wind slabs are possible near ridgelines and on leeward slopes.",
               "webURL":"https://nwac.us/forecasts/avalanche/stevens-pass"},
      "wsdot": {"passName":"Stevens Pass", "elevationFeet":4061, "weather":"Light snow",
                "roadCondition":"Open · Snow and ice on the roadway",
                "eastboundAdvisory":"Traction tires required", "westboundAdvisory":"Traction tires required",
                "cameras":[]}
    }
    """.utf8))

    static func session(map: SkiResortMap?) -> SkiSessionSummary {
        let start = DateComponents(calendar: Calendar(identifier: .gregorian),
                                   timeZone: TimeZone(identifier: "America/Los_Angeles"),
                                   year: 2026, month: 1, day: 15, hour: 9, minute: 12).date!
        typealias Lap = (lift: String, run: String, feet: Double, miles: Double, mph: Double,
                         skiMinutes: Int, liftMinutes: Int, restMinutes: Int)
        let laps: [Lap] = [
            ("Brooks Express", "Broadway",        548, 0.64, 26.2, 5, 5, 4),
            ("Brooks Express", "Brennan's Trail", 562, 0.62, 28.6, 5, 5, 3),
            ("Hogsback Express", "Rock 'N Blue",  772, 0.83, 32.1, 6, 7, 3),
            ("Hogsback Express", "Waterfall",     810, 0.85, 36.3, 6, 7, 5),
            ("Skyline", "Skid Road",            1_148, 1.40, 42.8, 9, 8, 3),
            ("Tye Mill", "Haagen Hill",           899, 0.91, 37.5, 7, 7, 4),
            ("Hogsback Express", "Rock 'N Blue",  762, 0.76, 32.4, 5, 7, 32),
            ("Tye Mill", "Skid Road",             824, 0.88, 34.6, 6, 7, 4),
            ("Tye Mill", "Haagen Hill",           843, 0.87, 33.1, 6, 7, 4),
            ("Hogsback Express", "Waterfall",     801, 0.85, 38.9, 6, 6, 5),
            ("Brooks Express", "Broadway",        560, 0.62, 31.4, 5, 5, 3),
            ("Brooks Express", "Brennan's Trail", 596, 0.66, 27.8, 5, 5, 5),
            ("Brooks Express", "Broadway",        600, 0.81, 29.3, 6, 7, 8),
            ("Brooks Express", "Brennan's Trail", 520, 0.61, 24.2, 4, 5, 5)
        ]
        var segments: [SkiSegment] = []
        var samples: [SkiTelemetrySample] = []
        var time = start
        for lap in laps {
            let lift = map?.lifts.first { $0.name.localizedCaseInsensitiveContains(lap.lift) }
            let run = map?.runs.first { $0.name.localizedCaseInsensitiveContains(lap.run) }
            let base = SkiCoordinate(latitude: 47.7448, longitude: -121.0890)
            let top = SkiCoordinate(latitude: 47.7371, longitude: -121.0978)
            let bend = SkiCoordinate(latitude: 47.7415, longitude: -121.0956)
            for kind in [SkiActivityState.lift, .run] {
                let uphill = kind == .lift
                let feature = uphill ? lift : run
                let path = feature?.polylines.max { $0.count < $1.count }
                    ?? (uphill ? [base, top] : [top, bend, base])
                let end = time.addingTimeInterval(Double(uphill ? lap.liftMinutes : lap.skiMinutes) * 60)
                let speed = (uphill ? 10.2 : lap.mph) / 2.236936
                let distance = uphill ? SkiMapMatcher.distanceMeters(path.first!, path.last!) : lap.miles * 1609.344
                segments.append(SkiSegment(
                    kind: kind, startDate: time, endDate: end, verticalMeters: lap.feet / 3.28084,
                    distanceMeters: distance, maxSpeedMPS: speed, matchedName: uphill ? lap.lift : lap.run,
                    matchedDifficulty: feature?.difficulty, coordinates: path
                ))
                for (index, point) in path.enumerated() {
                    let fraction = Double(index) / Double(max(1, path.count - 1))
                    let altitude = 4_040 + lap.feet * (uphill ? fraction : 1 - fraction)
                    samples.append(SkiTelemetrySample(
                        timestamp: time.addingTimeInterval(end.timeIntervalSince(time) * fraction),
                        latitude: point.latitude, longitude: point.longitude,
                        altitudeMeters: altitude / 3.28084, speedMetersPerSecond: speed
                    ))
                }
                time = end
            }
            time.addTimeInterval(Double(lap.restMinutes) * 60)
        }
        return SkiSessionSummary(startedAt: start, endedAt: time, segments: segments, samples: samples)
    }
}

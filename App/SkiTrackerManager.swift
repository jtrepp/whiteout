import Combine
import CoreLocation
import CoreMotion
import Foundation
import HealthKit
import SkiTrackerKit
import WatchConnectivity
#if canImport(ActivityKit)
import ActivityKit
#endif

@MainActor
final class SkiAppStore: NSObject, ObservableObject {
    let isDemo: Bool

    // MARK: - Resort & Map State
    @Published var selectedResort: SkiResort {
        didSet {
            guard !isDemo else { return }
            UserDefaults.standard.set(selectedResort.id, forKey: Self.selectedResortKey)
        }
    }
    @Published var resortMap: SkiResortMap?
    @Published var isLoadingMap = false
    @Published var isDetectingResort = false
    @Published var autoDetectedDistanceKM: Double?

    // MARK: - Live Tracking State
    @Published var isTracking = false
    @Published var isPaused = false
    @Published var liveState: SkiActivityState = .idle
    @Published var dutyCycleMode: DutyCycleMode = .coarseLiftOrIdle
    @Published var liveVerticalFeet: Double = 0
    @Published var liveRunCount: Int = 0
    @Published var liveSpeedMPH: Double = 0
    @Published var liveMaxSpeedMPH: Double = 0
    @Published var currentOrLastLabel = "Ready to ski"
    @Published var currentSegmentVerticalFeet: Double = 0
    @Published var currentSegmentDifficulty: SkiDifficulty?
    @Published var currentSegmentStartedAt: Date?
    @Published var sessionStartedAt: Date?
    // Only the open segment. Closed segments retain their own activity and geometry.
    @Published var liveTrack: [SkiCoordinate] = []
    @Published var liveSegments: [SkiSegment] = []
    @Published var watchHeartRate: Double?
    @Published var watchActiveCalories: Double?
    @Published var watchConnected = false
    @Published var statusMessage: String?

    // MARK: - History, Conditions & Live Lifts
    @Published var sessions: [SkiSessionSummary] = []
    @Published var selectedSessionID: UUID?
    @Published var morningCheck: MorningCheckSnapshot?
    @Published var isLoadingMorningCheck = false
    @Published var liftStatuses: LiftStatusSnapshot?
    @Published var isLoadingLiftStatuses = false

    @Published var miniHealthSyncEnabled: Bool {
        didSet {
            guard !isDemo else { return }
            UserDefaults.standard.set(miniHealthSyncEnabled, forKey: Self.syncEnabledKey)
        }
    }

    private static let syncEnabledKey = "whiteout.miniHealthSyncEnabled"
    private static let selectedResortKey = "whiteout.selectedResortID"
    private let mapCache = OpenSkiMapCache()
    private let locationManager = CLLocationManager()
    private let altimeter = CMAltimeter()
    private let healthStore = HKHealthStore()
    private var fsm: SkiStateMachine?
    private var latestRelativeBaro: Double?
    private var currentSegmentStartAltitudeMeters: Double?
    private var watchHRSamples: [SkiHeartRateSample] = []
    private var pendingAutoDetect = false

    #if canImport(ActivityKit)
    private var liveActivity: Activity<WhiteoutActivityAttributes>?
    #endif

    init(isDemo: Bool = false) {
        self.isDemo = isDemo
        self.miniHealthSyncEnabled = !isDemo && UserDefaults.standard.bool(forKey: Self.syncEnabledKey)
        let savedID = UserDefaults.standard.string(forKey: Self.selectedResortKey)
        let initialResort = savedID.flatMap(SkiResortCatalog.resort(id:)) ?? SkiResortCatalog.defaultResort
        self.selectedResort = initialResort
        super.init()

        loadBundledOrCachedMapSync(for: initialResort)
        if isDemo {
            applyDemoState(for: initialResort)
            return
        }

        locationManager.delegate = self
        locationManager.activityType = .otherNavigation
        locationManager.pausesLocationUpdatesAutomatically = false
        loadSessions()
        setupWatchConnectivity()

        Task {
            await loadResortMap(for: initialResort)
            await refreshLiftStatuses()
        }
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
            return Array(day.segments.prefix(max(0, 2 * liveRunCount - 1)))
        }
        return liveSegments
    }

    var timelineSegments: [SkiSegment] {
        if isTracking {
            return liveSegments.reversed()
        }
        return (selectedSession?.segments ?? []).reversed()
    }

    var currentLiftStatus: LiftStatusInfo? {
        guard liveState == .lift else { return nil }
        return LiftStatusService.match(featureName: currentOrLastLabel, in: liftStatuses)
    }

    // MARK: - Resort Selection & GPS Auto-Detect

    func selectResort(_ resort: SkiResort) {
        guard resort.id != selectedResort.id || resortMap == nil else { return }
        selectedResort = resort
        autoDetectedDistanceKM = nil
        liftStatuses = nil
        morningCheck = nil
        statusMessage = nil

        if isDemo {
            loadBundledOrCachedMapSync(for: resort)
            applyDemoState(for: resort)
            return
        }

        loadBundledOrCachedMapSync(for: resort)
        Task {
            await loadResortMap(for: resort)
            async let liftsTask: Void = refreshLiftStatuses()
            async let morningTask: Void = refreshMorningCheck()
            _ = await (liftsTask, morningTask)
        }
    }

    func autoDetectNearestResort() {
        if isDemo {
            autoDetectedDistanceKM = 0.4
            statusMessage = "Detected \(selectedResort.name) (0.4 km)"
            return
        }
        isDetectingResort = true
        pendingAutoDetect = true
        statusMessage = "Finding nearest ski resort…"
        locationManager.requestWhenInUseAuthorization()
        locationManager.requestLocation()
    }

    private func loadBundledOrCachedMapSync(for resort: SkiResort) {
        if let cached = mapCache.loadCached(resortID: resort.id) {
            resortMap = cached
            return
        }
        if resort.isBundledOffline, resort.id == "stevens-pass",
           let bundled = try? SkiResortMap.loadBundledStevensPass() {
            resortMap = bundled
            return
        }
        resortMap = nil
    }

    func loadResortMap(for resort: SkiResort, forceRefresh: Bool = false) async {
        isLoadingMap = true
        defer { isLoadingMap = false }
        do {
            let loaded = try await mapCache.loadOrFetch(resort: resort, forceRefresh: forceRefresh)
            if selectedResort.id == resort.id {
                resortMap = loaded
                // New resort map is active for future tracking sessions.
            }
        } catch {
            if selectedResort.id == resort.id, resortMap == nil {
                statusMessage = "Offline map unavailable for \(resort.name); GPS tracking still works."
            }
        }
    }

    private func applyDemoState(for resort: SkiResort) {
        let demoSession = DemoDay.session(resort: resort, map: resortMap)
        sessions = [demoSession]
        selectedSessionID = demoSession.id
        morningCheck = DemoDay.conditions(for: resort)
        liftStatuses = DemoDay.liftStatuses(for: resort, map: resortMap)
        startSkiDay()
    }

    // MARK: - First-Class iPhone-Only Tracking

    func startSkiDay() {
        guard !isTracking else { return }
        statusMessage = nil
        isPaused = false
        sessionStartedAt = Date()

        if isDemo {
            let demoRuns = sessions.first?.runs ?? []
            let activeRunIndex = max(0, demoRuns.count - 1)
            liveState = .run
            liveVerticalFeet = sessions.first?.totalVerticalFeet ?? 8_420
            liveRunCount = max(1, demoRuns.count)
            liveSpeedMPH = 31.4
            liveMaxSpeedMPH = sessions.first?.maxSpeedMPH ?? 42.8
            if demoRuns.indices.contains(activeRunIndex) {
                let run = demoRuns[activeRunIndex]
                currentOrLastLabel = run.matchedName ?? selectedResort.name
                currentSegmentDifficulty = run.matchedDifficulty
                currentSegmentVerticalFeet = run.verticalFeet * 0.78
                currentSegmentStartedAt = Date().addingTimeInterval(-135)
                liveTrack = Array(run.coordinates.prefix(max(2, run.coordinates.count * 4 / 5)))
            } else {
                currentOrLastLabel = selectedResort.name
                currentSegmentDifficulty = .intermediate
                currentSegmentVerticalFeet = 940
                currentSegmentStartedAt = Date().addingTimeInterval(-120)
            }
            liveSegments = Array((sessions.first?.segments ?? []).dropLast())
            isTracking = true
            startLiveActivity()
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
        currentSegmentVerticalFeet = 0
        currentSegmentDifficulty = nil
        currentSegmentStartedAt = Date()
        currentSegmentStartAltitudeMeters = nil
        liveTrack = []
        liveSegments = []
        watchHRSamples = []
        watchActiveCalories = nil
        latestRelativeBaro = nil
        currentOrLastLabel = selectedResort.name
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
        startLiveActivity()
    }

    func togglePause() {
        guard isTracking else { return }
        isPaused.toggle()
        if isPaused {
            liveSpeedMPH = 0
            statusMessage = "Tracking paused"
        } else {
            statusMessage = nil
        }
        updateLiveActivity()
    }

    func stopSkiDay() {
        guard isTracking else { return }
        isTracking = false
        isPaused = false
        liveState = .idle
        liveSpeedMPH = 0
        liveTrack = []
        currentSegmentVerticalFeet = 0
        currentSegmentDifficulty = nil
        currentSegmentStartedAt = nil
        currentOrLastLabel = "Day complete"
        endLiveActivity()

        if isDemo { return }
        locationManager.stopUpdatingLocation()
        locationManager.allowsBackgroundLocationUpdates = false
        altimeter.stopRelativeAltitudeUpdates()

        guard let fsm else { return }
        let summary = fsm.finishSession(
            resortName: selectedResort.name,
            heartRateSamples: watchHRSamples,
            activeCalories: watchActiveCalories,
            recordedWithWatch: !watchHRSamples.isEmpty
        )
        self.fsm = nil
        liveSegments = summary.segments
        liveVerticalFeet = summary.totalVerticalFeet
        liveRunCount = summary.runCount
        liveMaxSpeedMPH = summary.maxSpeedMPH
        dutyCycleMode = .coarseLiftOrIdle

        if let existing = liftStatuses {
            liftStatuses = LiftStatusService.mergingObservedWaits(into: existing, segments: summary.segments)
        }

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

    // MARK: - Live Activity (Lock Screen + Dynamic Island)

    private func startLiveActivity() {
        #if canImport(ActivityKit) && !WHITEOUT_NO_LIVE_ACTIVITIES
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let attrs = WhiteoutActivityAttributes(
            resortName: selectedResort.name,
            startedAt: sessionStartedAt ?? Date()
        )
        let state = makeActivityContentState()
        do {
            liveActivity = try Activity.request(
                attributes: attrs,
                content: .init(state: state, staleDate: nil),
                pushType: nil
            )
        } catch {
            // Live Activities may be unavailable in Simulator or restricted by user settings.
        }
        #endif
    }

    private func updateLiveActivity() {
        #if canImport(ActivityKit)
        guard let liveActivity else { return }
        let state = makeActivityContentState()
        Task {
            await liveActivity.update(.init(state: state, staleDate: nil))
        }
        #endif
    }

    private func endLiveActivity() {
        #if canImport(ActivityKit)
        guard let liveActivity else { return }
        let finalState = makeActivityContentState()
        Task {
            await liveActivity.end(.init(state: finalState, staleDate: nil), dismissalPolicy: .immediate)
        }
        self.liveActivity = nil
        #endif
    }

    #if canImport(ActivityKit)
    private func makeActivityContentState() -> WhiteoutActivityAttributes.ContentState {
        WhiteoutActivityAttributes.ContentState(
            stateRaw: liveState.rawValue,
            currentLabel: currentOrLastLabel,
            verticalFeet: Int(liveVerticalFeet.rounded()),
            runCount: liveRunCount,
            currentSpeedMPH: liveSpeedMPH,
            topSpeedMPH: liveMaxSpeedMPH,
            isPaused: isPaused
        )
    }
    #endif

    // MARK: - Morning Check & Live Lift Status

    func refreshMorningCheck() async {
        if isDemo {
            morningCheck = DemoDay.conditions(for: selectedResort)
            liftStatuses = DemoDay.liftStatuses(for: selectedResort, map: resortMap)
            return
        }
        guard !isLoadingMorningCheck else { return }
        isLoadingMorningCheck = true
        defer { isLoadingMorningCheck = false }
        let resort = selectedResort
        let snap = await MorningCheckFeeds.fetchSnapshot(for: resort)
        if selectedResort.id == resort.id {
            morningCheck = snap
        }
        await refreshLiftStatuses()
    }

    func refreshLiftStatuses() async {
        if isDemo {
            liftStatuses = DemoDay.liftStatuses(for: selectedResort, map: resortMap)
            return
        }
        guard !isLoadingLiftStatuses else { return }
        isLoadingLiftStatuses = true
        defer { isLoadingLiftStatuses = false }
        let resort = selectedResort
        if var snap = await LiftStatusService.fetch(for: resort) {
            let activeSegments = isTracking ? liveSegments : (selectedSession?.segments ?? [])
            snap = LiftStatusService.mergingObservedWaits(into: snap, segments: activeSegments)
            if selectedResort.id == resort.id {
                liftStatuses = snap
            }
        }
    }

    // MARK: - Local Apple HealthKit Write

    private func saveToLocalAppleHealth(_ summary: SkiSessionSummary) async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let workoutType = HKObjectType.workoutType()
        let distanceType = HKQuantityType.quantityType(forIdentifier: .distanceDownhillSnowSports)
        var shareTypes: Set<HKSampleType> = [workoutType]
        if let distanceType { shareTypes.insert(distanceType) }
        do {
            try await healthStore.requestAuthorization(toShare: shareTypes, read: [])
            let config = HKWorkoutConfiguration()
            config.activityType = .downhillSkiing
            config.locationType = .outdoor
            let builder = HKWorkoutBuilder(healthStore: healthStore, configuration: config, device: .local())
            try await builder.beginCollection(at: summary.startedAt)
            if let distanceType, summary.totalDownhillDistanceMeters > 0 {
                let qty = HKQuantity(unit: .meter(), doubleValue: summary.totalDownhillDistanceMeters)
                let sample = HKQuantitySample(type: distanceType, quantity: qty, start: summary.startedAt, end: summary.endedAt)
                try await builder.addSamples([sample])
            }
            try await builder.endCollection(at: summary.endedAt)
            _ = try await builder.finishWorkout()
        } catch {
            statusMessage = "Saved locally; HealthKit write skipped (\(error.localizedDescription))."
        }
    }

    // MARK: - Opt-in HAE Sync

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

    // MARK: - Persistence & GPX Export

    private var documentsDir: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private var sessionsFileURL: URL {
        documentsDir.appendingPathComponent("ski_sessions.json")
    }

    func writeGPXFile(for session: SkiSessionSummary) -> URL? {
        let gpx = GPXCodec.exportGPX(session: session)
        let file = documentsDir.appendingPathComponent("whiteout-\(session.id.uuidString.prefix(8)).gpx")
        do {
            try Data(gpx.utf8).write(to: file)
            return file
        } catch {
            return nil
        }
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
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            if self.pendingAutoDetect {
                self.pendingAutoDetect = false
                self.isDetectingResort = false
                self.statusMessage = "Could not detect location: \(error.localizedDescription)"
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor in
            if self.pendingAutoDetect, let loc = locations.last {
                self.pendingAutoDetect = false
                self.isDetectingResort = false
                let coord = SkiCoordinate(latitude: loc.coordinate.latitude, longitude: loc.coordinate.longitude)
                if let match = SkiResortCatalog.nearestResort(to: coord) {
                    self.autoDetectedDistanceKM = match.distanceKM
                    self.selectResort(match.resort)
                    self.statusMessage = String(format: "Auto-detected %@ (%.1f km away)", match.resort.name, match.distanceKM)
                } else {
                    self.statusMessage = "No catalog resort within 45 km — pick one manually."
                }
                if !self.isTracking { return }
            }

            guard self.isTracking, !self.isPaused, let fsm = self.fsm else { return }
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
                    self.currentSegmentStartedAt = sample.timestamp
                    self.currentSegmentStartAltitudeMeters = sample.altitudeMeters
                    self.currentSegmentVerticalFeet = 0
                    self.currentSegmentDifficulty = nil
                    self.currentOrLastLabel = newState == .idle ? "Taking a break" : self.selectedResort.name
                }
                self.liveState = newState
                self.liveSegments = fsm.segments
                self.liveVerticalFeet = fsm.currentVerticalMeters * 3.28084
                self.liveRunCount = fsm.currentRunCount
                let mph = max(0, loc.speed) * 2.236936
                self.liveSpeedMPH = mph
                if newState == .run && mph > self.liveMaxSpeedMPH {
                    self.liveMaxSpeedMPH = mph
                }
                if let startAlt = self.currentSegmentStartAltitudeMeters {
                    let deltaM = newState == .run ? max(0, startAlt - sample.altitudeMeters) : max(0, sample.altitudeMeters - startAlt)
                    self.currentSegmentVerticalFeet = deltaM * 3.28084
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
                    if let feature = match?.feature {
                        if !feature.name.hasPrefix("Unnamed") {
                            self.currentOrLastLabel = feature.name
                        }
                        if newState == .run {
                            self.currentSegmentDifficulty = feature.difficulty
                        }
                    }
                }
                self.updateLiveActivity()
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
            if let bpm = userInfo["hr"] as? Double {
                self.watchHeartRate = bpm
                self.watchHRSamples.append(SkiHeartRateSample(timestamp: Date(), bpm: bpm))
            }
            if let kcal = userInfo["kcal"] as? Double {
                self.watchActiveCalories = kcal
            }
        }
    }
}

// MARK: - Demo Mode (Multi-Resort Aware)

private enum DemoDay {
    static func session(resort: SkiResort, map: SkiResortMap?) -> SkiSessionSummary {
        let start = Date().addingTimeInterval(-3.5 * 3600)
        var cursor = start
        var segments: [SkiSegment] = []

        let namedLifts = (map?.lifts ?? []).filter { !$0.name.hasPrefix("Unnamed") }
        let namedRuns = (map?.runs ?? []).filter { !$0.name.hasPrefix("Unnamed") }

        let fallbackLifts = ["Summit Express", "Alpine Quad", "Base Gondola"]
        let fallbackRuns: [(String, SkiDifficulty)] = [
            ("Main Bowl", .intermediate),
            ("Ridge Line", .advanced),
            ("Powder Chute", .expert),
            ("Meadow Cruiser", .easy),
            ("Glade Run", .intermediate)
        ]

        let lapCount = 6
        for i in 0..<lapCount {
            let liftFeature = namedLifts.isEmpty ? nil : namedLifts[i % namedLifts.count]
            let liftName = liftFeature?.name ?? fallbackLifts[i % fallbackLifts.count]
            let liftCoords = liftFeature?.polylines.first ?? [resort.coordinate]
            let liftStart = cursor
            let liftEnd = liftStart.addingTimeInterval(390)
            segments.append(SkiSegment(
                kind: .lift,
                startDate: liftStart,
                endDate: liftEnd,
                verticalMeters: 340,
                distanceMeters: 1350,
                maxSpeedMPS: 4.9,
                matchedName: liftName,
                matchedDifficulty: .lift,
                coordinates: liftCoords
            ))

            let runFeature = namedRuns.isEmpty ? nil : namedRuns[i % namedRuns.count]
            let runName = runFeature?.name ?? fallbackRuns[i % fallbackRuns.count].0
            let runDiff = runFeature?.difficulty ?? fallbackRuns[i % fallbackRuns.count].1
            let runCoords = runFeature?.polylines.first ?? [resort.coordinate]
            let runStart = liftEnd.addingTimeInterval(45)
            let runEnd = runStart.addingTimeInterval(260)
            let topMPS = 14.5 + Double(i % 4) * 1.6
            segments.append(SkiSegment(
                kind: .run,
                startDate: runStart,
                endDate: runEnd,
                verticalMeters: 340 + Double(i % 3) * 45,
                distanceMeters: 1950 + Double(i % 3) * 280,
                maxSpeedMPS: topMPS,
                matchedName: runName,
                matchedDifficulty: runDiff,
                coordinates: runCoords
            ))
            cursor = runEnd.addingTimeInterval(240)
        }

        return SkiSessionSummary(
            startedAt: start,
            endedAt: cursor,
            resortName: resort.name,
            segments: segments,
            samples: []
        )
    }

    static func conditions(for resort: SkiResort) -> MorningCheckSnapshot {
        let now = Date()
        let openMeteo = OpenMeteoForecast(
            currentTempF: 23.0,
            windSpeedMPH: 11.0,
            currentSnowfallInches: 0.3,
            weatherCode: 73,
            weatherSummary: "Snowfall",
            snowfallNext24hInches: 7.5,
            snowfallNext72hInches: 16.0,
            highTempF: 27.0,
            lowTempF: 17.0,
            precipChancePercent: 80,
            freezingLevelFeet: Double(max(1500, resort.baseElevationFeet - 600)),
            fetchedAt: now
        )
        let nws = resort.country == "US" ? NWSForecast(
            currentTempF: 24.0,
            windSpeedMPH: 12.0,
            snowfallNext24hInches: 8.0,
            snowfallNext48hInches: 14.0,
            snowLevelFeet: Double(max(1500, resort.baseElevationFeet - 500)),
            precipChancePercent: 85,
            fetchedAt: now
        ) : nil

        let adapter = resort.regionalAdapter
        let snotel = adapter?.snotelStationTriplet != nil ? SNOTELReport(
            stationId: adapter?.snotelStationTriplet ?? "",
            latestDate: "Today",
            snowDepthInches: 78,
            snowDepth24hDeltaInches: 6,
            sweInches: 24.5,
            tempF: 22,
            seasonPrecipInches: 41.2
        ) : nil

        let nwac = adapter?.nwacZoneID != nil ? NWACForecast(
            zoneName: adapter?.nwacZoneName ?? resort.name,
            upperDanger: .considerable,
            middleDanger: .moderate,
            lowerDanger: .low,
            bottomLine: "Fresh storm slabs on leeward upper slopes; stick to lower-angle terrain above treeline.",
            publishedAt: "06:30 AM",
            webURL: URL(string: "https://nwac.us/forecasts/avalanche/\(adapter?.nwacWebSlug ?? "stevens-pass")")!
        ) : nil

        let wsdot = adapter?.wsdotPassKeyword != nil ? WSDOTPassReport(
            passName: "\(resort.name) Corridor",
            elevationFeet: resort.baseElevationFeet,
            weather: "Light Snow",
            roadCondition: "Compact snow and ice on the roadway",
            eastboundAdvisory: "Traction tires advised",
            westboundAdvisory: "Traction tires advised",
            cameras: []
        ) : nil

        return MorningCheckSnapshot(
            resortID: resort.id,
            resortName: resort.name,
            fetchedAt: now,
            openMeteo: openMeteo,
            nws: nws,
            snotel: snotel,
            snotelLabel: adapter?.snotelStationName,
            nwac: nwac,
            wsdot: wsdot,
            wsdotLabel: adapter?.wsdotLabel,
            errors: []
        )
    }

    static func liftStatuses(for resort: SkiResort, map: SkiResortMap?) -> LiftStatusSnapshot {
        let liftNames = (map?.lifts ?? []).map(\.name).filter { !$0.hasPrefix("Unnamed") }
        let names = liftNames.isEmpty ? ["Summit Express", "Alpine Quad", "Base Gondola", "North Bowl"] : Array(liftNames.prefix(8))
        let items = names.enumerated().map { idx, name in
            let status: LiftOperationalStatus = idx == names.count - 1 ? .hold : (idx == names.count - 2 ? .closed : .open)
            let wait: Int? = status == .open ? (idx % 3 == 0 ? 4 : (idx % 2 == 0 ? 2 : nil)) : nil
            return LiftStatusInfo(
                id: "demo-\(idx)",
                name: name,
                status: status,
                waitMinutes: wait,
                waitSource: wait != nil ? .official : .none
            )
        }
        return LiftStatusSnapshot(resortID: resort.id, source: "Demo Feed", lifts: items)
    }
}

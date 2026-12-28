import Combine
import CoreMotion
import Foundation
import HealthKit
import WatchConnectivity

@MainActor
final class WatchSkiWorkoutManager: NSObject, ObservableObject {
    @Published var isActive = false
    @Published var motionState = "Ready"
    @Published var heartRate: Double?
    @Published var activeCalories: Double = 0
    @Published var verticalFeetDescended: Double = 0
    @Published var runSegmentsDetected: Int = 0
    @Published var statusNote: String?

    private let healthStore = HKHealthStore()
    private let altimeter = CMAltimeter()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var lastBaroMeters: Double?
    private var lastSyncSent: Date = .distantPast

    override init() {
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    func startSkiWorkout() async {
        guard !isActive else { return }
        let distType = HKQuantityType(.distanceDownhillSnowSports)
        let hrType = HKQuantityType(.heartRate)
        let energyType = HKQuantityType(.activeEnergyBurned)
        let share: Set<HKSampleType> = [HKObjectType.workoutType(), distType, energyType]
        let read: Set<HKObjectType> = [hrType, energyType, distType]

        do {
            try await healthStore.requestAuthorization(toShare: share, read: read)
            let config = HKWorkoutConfiguration()
            config.activityType = .downhillSkiing
            config.locationType = .outdoor

            let workoutSession = try HKWorkoutSession(healthStore: healthStore, configuration: config)
            let workoutBuilder = workoutSession.associatedWorkoutBuilder()
            workoutBuilder.dataSource = HKLiveWorkoutDataSource(healthStore: healthStore, workoutConfiguration: config)

            workoutSession.delegate = self
            workoutBuilder.delegate = self

            session = workoutSession
            builder = workoutBuilder

            let start = Date()
            // IMPORTANT: Never pause a .downhillSkiing HKWorkoutSession; Apple stops background execution on pause.
            // We stay active and use .motionPaused / .motionResumed events + barometer to track lifts vs runs.
            workoutSession.startActivity(with: start)
            try await workoutBuilder.beginCollection(at: start)

            isActive = true
            motionState = "Active"
            verticalFeetDescended = 0
            runSegmentsDetected = 0
            lastBaroMeters = nil
            startBarometer()
            sendToPhone(["command": "start"])
            statusNote = "Running (iPhone handles GPS)"
        } catch {
            statusNote = "Start error: \(error.localizedDescription)"
        }
    }

    func endSkiWorkout() async {
        guard isActive else { return }
        isActive = false
        motionState = "Finished"
        altimeter.stopRelativeAltitudeUpdates()

        let end = Date()
        session?.end()
        if let builder {
            try? await builder.endCollection(at: end)
            _ = try? await builder.finishWorkout()
        }
        session = nil
        builder = nil

        var summary: [String: Any] = [
            "command": "stop",
            "activeCalories": activeCalories,
            "verticalFeet": verticalFeetDescended
        ]
        if let hr = heartRate { summary["heartRate"] = hr }
        sendToPhone(summary)
        statusNote = "Synced to iPhone"
    }

    private func startBarometer() {
        guard CMAltimeter.isRelativeAltitudeAvailable() else { return }
        altimeter.startRelativeAltitudeUpdates(to: .main) { [weak self] data, _ in
            guard let self, let data else { return }
            let meters = data.relativeAltitude.doubleValue
            Task { @MainActor in
                if let prev = self.lastBaroMeters {
                    let delta = meters - prev
                    if delta < -0.25 {
                        self.verticalFeetDescended += (-delta) * 3.28084
                    }
                }
                self.lastBaroMeters = meters
            }
        }
    }

    private func sendToPhone(_ info: [String: Any]) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        WCSession.default.transferUserInfo(info)
    }
}

extension WatchSkiWorkoutManager: HKWorkoutSessionDelegate {
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState, from fromState: HKWorkoutSessionState, date: Date) {}
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        Task { @MainActor in self.statusNote = error.localizedDescription }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didGenerate event: HKWorkoutEvent) {
        Task { @MainActor in
            switch event.type {
            case .motionPaused:
                self.motionState = "Lift / Idle"
            case .motionResumed:
                self.motionState = "Skiing Run"
            case .segment:
                self.runSegmentsDetected += 1
            default:
                break
            }
        }
    }
}

extension WatchSkiWorkoutManager: HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}

    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        Task { @MainActor in
            if let hrStats = workoutBuilder.statistics(for: HKQuantityType(.heartRate)),
               let bpm = hrStats.mostRecentQuantity()?.doubleValue(for: HKUnit.count().unitDivided(by: .minute())) {
                self.heartRate = bpm
            }
            if let calStats = workoutBuilder.statistics(for: HKQuantityType(.activeEnergyBurned)),
               let kcal = calStats.sumQuantity()?.doubleValue(for: .kilocalorie()) {
                self.activeCalories = kcal
            }
            // Batch transferUserInfo at most every 60s (never per-tick) to save battery
            if Date().timeIntervalSince(self.lastSyncSent) >= 60 {
                self.lastSyncSent = Date()
                var payload: [String: Any] = ["activeCalories": self.activeCalories]
                if let hr = self.heartRate { payload["heartRate"] = hr }
                self.sendToPhone(payload)
            }
        }
    }
}

extension WatchSkiWorkoutManager: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {}
}

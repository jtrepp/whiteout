#if os(iOS) && canImport(ActivityKit)
import ActivityKit
import Foundation

public struct WhiteoutActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public var stateRaw: String
        public var currentLabel: String
        public var verticalFeet: Int
        public var runCount: Int
        public var currentSpeedMPH: Double
        public var topSpeedMPH: Double
        public var isPaused: Bool

        public init(
            stateRaw: String,
            currentLabel: String,
            verticalFeet: Int,
            runCount: Int,
            currentSpeedMPH: Double,
            topSpeedMPH: Double,
            isPaused: Bool = false
        ) {
            self.stateRaw = stateRaw
            self.currentLabel = currentLabel
            self.verticalFeet = verticalFeet
            self.runCount = runCount
            self.currentSpeedMPH = currentSpeedMPH
            self.topSpeedMPH = topSpeedMPH
            self.isPaused = isPaused
        }
    }

    public var resortName: String
    public var startedAt: Date

    public init(resortName: String, startedAt: Date = Date()) {
        self.resortName = resortName
        self.startedAt = startedAt
    }
}
#endif

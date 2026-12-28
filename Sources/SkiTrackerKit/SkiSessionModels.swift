import Foundation

public enum SkiActivityState: String, Codable, Equatable, Sendable {
    case idle
    case lift
    case run

    public var displayName: String {
        switch self {
        case .idle: return "Idle"
        case .lift: return "Lift"
        case .run: return "Run"
        }
    }
}

public enum DutyCycleMode: String, Equatable, Sendable {
    case highAccuracyRun      // kCLLocationAccuracyBest, distanceFilter: 5m
    case coarseLiftOrIdle     // kCLLocationAccuracyNearestTenMeters / HundredMeters, distanceFilter: 25m
}

public struct SkiTelemetrySample: Codable, Equatable, Sendable {
    public var timestamp: Date
    public var latitude: Double
    public var longitude: Double
    public var altitudeMeters: Double
    /// Relative altitude change from CMAltimeter (preferred for vertical trend when present).
    public var relativeBaroMeters: Double?
    /// GPS elevation after glitch repair but before median smoothing. Used for vertical totals.
    public var repairedAltitudeMeters: Double?
    public var speedMetersPerSecond: Double
    public var horizontalAccuracy: Double

    public var coordinate: SkiCoordinate {
        SkiCoordinate(latitude: latitude, longitude: longitude, elevationMeters: altitudeMeters)
    }

    public init(
        timestamp: Date,
        latitude: Double,
        longitude: Double,
        altitudeMeters: Double,
        relativeBaroMeters: Double? = nil,
        repairedAltitudeMeters: Double? = nil,
        speedMetersPerSecond: Double,
        horizontalAccuracy: Double = 8.0
    ) {
        self.timestamp = timestamp
        self.latitude = latitude
        self.longitude = longitude
        self.altitudeMeters = altitudeMeters
        self.relativeBaroMeters = relativeBaroMeters
        self.repairedAltitudeMeters = repairedAltitudeMeters
        self.speedMetersPerSecond = speedMetersPerSecond
        self.horizontalAccuracy = horizontalAccuracy
    }
}

public struct SkiHeartRateSample: Codable, Equatable, Sendable {
    public var timestamp: Date
    public var bpm: Double

    public init(timestamp: Date, bpm: Double) {
        self.timestamp = timestamp
        self.bpm = bpm
    }
}

public struct SkiSegment: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var kind: SkiActivityState
    public var startDate: Date
    public var endDate: Date
    /// Positive vertical meters (ascent for lifts, descent for runs).
    public var verticalMeters: Double
    public var distanceMeters: Double
    public var maxSpeedMPS: Double
    public var matchedName: String?
    public var matchedDifficulty: SkiDifficulty?
    public var coordinates: [SkiCoordinate]

    public var duration: TimeInterval { max(0, endDate.timeIntervalSince(startDate)) }
    public var verticalFeet: Double { verticalMeters * 3.28084 }
    public var distanceMiles: Double { distanceMeters / 1609.344 }
    public var maxSpeedMPH: Double { maxSpeedMPS * 2.236936 }

    public init(
        id: UUID = UUID(),
        kind: SkiActivityState,
        startDate: Date,
        endDate: Date,
        verticalMeters: Double,
        distanceMeters: Double,
        maxSpeedMPS: Double,
        matchedName: String? = nil,
        matchedDifficulty: SkiDifficulty? = nil,
        coordinates: [SkiCoordinate] = []
    ) {
        self.id = id
        self.kind = kind
        self.startDate = startDate
        self.endDate = endDate
        self.verticalMeters = verticalMeters
        self.distanceMeters = distanceMeters
        self.maxSpeedMPS = maxSpeedMPS
        self.matchedName = matchedName
        self.matchedDifficulty = matchedDifficulty
        self.coordinates = coordinates
    }
}

public struct SkiSessionSummary: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var startedAt: Date
    public var endedAt: Date
    public var resortName: String
    public var segments: [SkiSegment]
    public var samples: [SkiTelemetrySample]
    public var heartRateSamples: [SkiHeartRateSample]
    public var activeCalories: Double?
    public var recordedWithWatch: Bool

    public var runs: [SkiSegment] { segments.filter { $0.kind == .run } }
    public var lifts: [SkiSegment] { segments.filter { $0.kind == .lift } }
    public var runCount: Int { runs.count }
    public var liftCount: Int { lifts.count }
    public var totalVerticalMeters: Double { runs.reduce(0) { $0 + $1.verticalMeters } }
    public var totalVerticalFeet: Double { totalVerticalMeters * 3.28084 }
    public var totalDownhillDistanceMeters: Double { runs.reduce(0) { $0 + $1.distanceMeters } }
    public var totalDownhillDistanceMiles: Double { totalDownhillDistanceMeters / 1609.344 }
    public var maxSpeedMPS: Double { runs.map(\.maxSpeedMPS).max() ?? 0 }
    public var maxSpeedMPH: Double { maxSpeedMPS * 2.236936 }
    public var duration: TimeInterval { max(0, endedAt.timeIntervalSince(startedAt)) }

    public init(
        id: UUID = UUID(),
        startedAt: Date,
        endedAt: Date,
        resortName: String = "Stevens Pass",
        segments: [SkiSegment],
        samples: [SkiTelemetrySample],
        heartRateSamples: [SkiHeartRateSample] = [],
        activeCalories: Double? = nil,
        recordedWithWatch: Bool = false
    ) {
        self.id = id
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.resortName = resortName
        self.segments = segments
        self.samples = samples
        self.heartRateSamples = heartRateSamples
        self.activeCalories = activeCalories
        self.recordedWithWatch = recordedWithWatch
    }
}

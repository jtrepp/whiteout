import Foundation

/// Opt-in Health Auto Export (HAE) JSON v2 workout sync to a server you run.
/// Defaults to OFF (isEnabled == false), and the endpoint is a placeholder until you
/// set your own, so ski days are never uploaded anywhere unless you turn sync on.
public struct HAESkiSyncConfig: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var endpointURL: URL

    public static let defaultEndpoint = URL(string: "https://your-server.example.com/v1/workouts")!

    public init(isEnabled: Bool = false, endpointURL: URL = defaultEndpoint) {
        self.isEnabled = isEnabled
        self.endpointURL = endpointURL
    }
}

public struct HAEQuantity: Encodable, Equatable, Sendable {
    public var qty: Double
    public var units: String
    public init(_ qty: Double, _ units: String) { self.qty = qty; self.units = units }
}

public struct HAEHeartRateSummary: Encodable, Equatable, Sendable {
    public var min: Double
    public var avg: Double
    public var max: Double
}

public struct HAERoutePoint: Encodable, Equatable, Sendable {
    public var latitude: Double
    public var longitude: Double
    public var altitude: Double?
    public var speed: Double?
    public var timestamp: String
}

public struct HAELap: Encodable, Equatable, Sendable {
    public var type = "lap"
    public var start: String
    public var end: String
}

public struct HAESource: Encodable, Equatable, Sendable {
    public var name: String
    public var identifier: String
}

public struct HAESkiWorkoutPayload: Encodable, Equatable, Sendable {
    public struct DataEnvelope: Encodable, Equatable, Sendable {
        public var workouts: [HAESkiWorkout]
    }
    public var data: DataEnvelope
}

public struct HAESkiWorkout: Encodable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var start: String
    public var end: String
    public var duration: Double
    public var location: String
    public var source: HAESource
    public var activeEnergyBurned: HAEQuantity?
    public var distance: HAEQuantity
    public var distanceDownhillSnowSports: HAEQuantity
    public var elevationDown: HAEQuantity
    public var heartRate: HAEHeartRateSummary?
    public var route: [HAERoutePoint]
    public var laps: [HAELap]?
}

public enum HAESkiSync {
    public static func formatDate(_ date: Date, timeZone: TimeZone = .autoupdatingCurrent) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = timeZone
        f.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
        return f.string(from: date)
    }

    public static func buildPayload(
        from session: SkiSessionSummary,
        timeZone: TimeZone = .autoupdatingCurrent
    ) -> HAESkiWorkoutPayload {
        let hrValues = session.heartRateSamples.map(\.bpm).filter { $0 > 0 }
        let hrSummary: HAEHeartRateSummary? = hrValues.isEmpty ? nil : HAEHeartRateSummary(
            min: hrValues.min()!,
            avg: (hrValues.reduce(0, +) / Double(hrValues.count) * 10).rounded() / 10,
            max: hrValues.max()!
        )

        let route = session.samples.map { s in
            HAERoutePoint(
                latitude: s.latitude,
                longitude: s.longitude,
                altitude: s.altitudeMeters,
                speed: s.speedMetersPerSecond,
                timestamp: formatDate(s.timestamp, timeZone: timeZone)
            )
        }

        let runLaps = session.runs.map {
            HAELap(start: formatDate($0.startDate, timeZone: timeZone), end: formatDate($0.endDate, timeZone: timeZone))
        }

        let miles = (session.totalDownhillDistanceMiles * 1000).rounded() / 1000
        let workout = HAESkiWorkout(
            id: session.id.uuidString.uppercased(),
            name: "Downhill Skiing",
            start: formatDate(session.startedAt, timeZone: timeZone),
            end: formatDate(session.endedAt, timeZone: timeZone),
            duration: session.duration,
            location: "Outdoor",
            source: HAESource(name: "Whiteout", identifier: "com.example.whiteout"),
            activeEnergyBurned: session.activeCalories.map { HAEQuantity($0, "kcal") },
            distance: HAEQuantity(miles, "mi"),
            distanceDownhillSnowSports: HAEQuantity(miles, "mi"),
            elevationDown: HAEQuantity((session.totalVerticalFeet * 10).rounded() / 10, "ft"),
            heartRate: hrSummary,
            route: route,
            laps: runLaps.isEmpty ? nil : runLaps
        )
        return HAESkiWorkoutPayload(data: .init(workouts: [workout]))
    }

    public static func upload(
        session: SkiSessionSummary,
        config: HAESkiSyncConfig,
        urlSession: URLSession = .shared
    ) async throws -> Bool {
        guard config.isEnabled else { return false }
        var req = URLRequest(url: config.endpointURL)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode(buildPayload(from: session))
        let (_, response) = try await urlSession.data(for: req)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw NSError(domain: "HAESkiSync", code: 1, userInfo: [NSLocalizedDescriptionKey: "Workout sync returned non-2xx"])
        }
        return true
    }
}

import Foundation

public struct SkiCoordinate: Codable, Equatable, Hashable, Sendable {
    public var latitude: Double
    public var longitude: Double
    public var elevationMeters: Double?

    public init(latitude: Double, longitude: Double, elevationMeters: Double? = nil) {
        self.latitude = latitude
        self.longitude = longitude
        self.elevationMeters = elevationMeters
    }
}

public enum SkiFeatureKind: String, Codable, Equatable, Sendable {
    case run
    case lift
}

public enum SkiDifficulty: String, Codable, Equatable, Sendable, CaseIterable {
    case novice
    case easy
    case intermediate
    case advanced
    case expert
    case freeride
    case lift
    case unknown

    public var displayLabel: String {
        switch self {
        case .novice, .easy: return "Green"
        case .intermediate: return "Blue"
        case .advanced: return "Black"
        case .expert: return "Double Black"
        case .freeride: return "Backcountry"
        case .lift: return "Lift"
        case .unknown: return "Run"
        }
    }
}

public struct SkiFeature: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var kind: SkiFeatureKind
    public var name: String
    public var difficulty: SkiDifficulty
    public var liftType: String?
    public var polylines: [[SkiCoordinate]]

    public init(
        id: String,
        kind: SkiFeatureKind,
        name: String,
        difficulty: SkiDifficulty,
        liftType: String? = nil,
        polylines: [[SkiCoordinate]]
    ) {
        self.id = id
        self.kind = kind
        self.name = name
        self.difficulty = difficulty
        self.liftType = liftType
        self.polylines = polylines
    }
}

public struct SkiResortMetadata: Codable, Equatable, Sendable {
    public var resort: String
    public var source: String
    public var runCount: Int
    public var liftCount: Int
    public var bbox: [Double]
}

public struct SkiResortMap: Equatable, Sendable {
    public var metadata: SkiResortMetadata
    public var runs: [SkiFeature]
    public var lifts: [SkiFeature]

    public var allFeatures: [SkiFeature] { lifts + runs }

    public init(metadata: SkiResortMetadata, runs: [SkiFeature], lifts: [SkiFeature]) {
        self.metadata = metadata
        self.runs = runs
        self.lifts = lifts
    }

    public static func loadBundledStevensPass(bundle: Bundle? = nil) throws -> SkiResortMap {
        var candidates: [Bundle] = []
        if let bundle { candidates.append(bundle) }
        #if SWIFT_PACKAGE
        candidates.append(Bundle.module)
        #endif
        candidates.append(Bundle.main)
        for b in candidates {
            if let url = b.url(forResource: "stevens_pass", withExtension: "geojson") {
                return try decode(from: Data(contentsOf: url))
            }
        }
        throw SkiMapError.resourceNotFound("stevens_pass.geojson")
    }

    public static func decode(from data: Data) throws -> SkiResortMap {
        let raw = try JSONDecoder().decode(RawFeatureCollection.self, from: data)
        var runs: [SkiFeature] = []
        var lifts: [SkiFeature] = []
        for f in raw.features {
            let polylines = f.geometry.toPolylines()
            guard !polylines.isEmpty else { continue }
            let kind = SkiFeatureKind(rawValue: f.properties.kind) ?? .run
            let diff = SkiDifficulty(rawValue: f.properties.difficulty) ?? (kind == .lift ? .lift : .unknown)
            let feature = SkiFeature(
                id: f.properties.id,
                kind: kind,
                name: f.properties.name,
                difficulty: diff,
                liftType: f.properties.liftType,
                polylines: polylines
            )
            if kind == .lift {
                lifts.append(feature)
            } else {
                runs.append(feature)
            }
        }
        return SkiResortMap(metadata: raw.metadata, runs: runs, lifts: lifts)
    }
}

public enum SkiMapError: Error, LocalizedError {
    case resourceNotFound(String)

    public var errorDescription: String? {
        switch self {
        case .resourceNotFound(let name): return "Bundled ski map resource not found: \(name)"
        }
    }
}

// MARK: - Raw GeoJSON decoding

private struct RawFeatureCollection: Decodable {
    let metadata: SkiResortMetadata
    let features: [RawFeature]
}

private struct RawFeature: Decodable {
    let properties: RawProperties
    let geometry: RawGeometry
}

private struct RawProperties: Decodable {
    let id: String
    let kind: String
    let name: String
    let difficulty: String
    let liftType: String?
}

private struct RawGeometry: Decodable {
    let type: String
    let coordinates: RawCoords

    func toPolylines() -> [[SkiCoordinate]] {
        switch coordinates {
        case .line(let pts):
            let mapped = pts.compactMap(Self.makeCoord)
            return mapped.isEmpty ? [] : [mapped]
        case .multiLine(let lines):
            return lines.map { $0.compactMap(Self.makeCoord) }.filter { !$0.isEmpty }
        }
    }

    private static func makeCoord(_ arr: [Double]) -> SkiCoordinate? {
        guard arr.count >= 2 else { return nil }
        return SkiCoordinate(latitude: arr[1], longitude: arr[0], elevationMeters: arr.count >= 3 ? arr[2] : nil)
    }
}

private enum RawCoords: Decodable {
    case line([[Double]])
    case multiLine([[[Double]]])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let single = try? container.decode([[Double]].self) {
            self = .line(single)
        } else {
            self = .multiLine(try container.decode([[[Double]]].self))
        }
    }
}

// MARK: - Offline Polyline Matcher

public struct SkiMatchResult: Equatable, Sendable {
    public var feature: SkiFeature
    public var medianDistanceMeters: Double
    public var inlierFraction: Double
}

public struct SkiMapMatcher: Sendable {
    public let map: SkiResortMap

    public init(map: SkiResortMap) {
        self.map = map
    }

    /// Fast equirectangular distance in meters (accurate to <0.1% at ski-resort scale).
    public static func distanceMeters(_ a: SkiCoordinate, _ b: SkiCoordinate) -> Double {
        let latRad = ((a.latitude + b.latitude) * 0.5) * .pi / 180.0
        let dy = (b.latitude - a.latitude) * 111_132.92
        let dx = (b.longitude - a.longitude) * 111_412.84 * cos(latRad)
        return hypot(dx, dy)
    }

    /// Distance in meters from point p to line segment a-b.
    public static func pointToSegmentDistanceMeters(
        _ p: SkiCoordinate,
        _ a: SkiCoordinate,
        _ b: SkiCoordinate
    ) -> Double {
        let latRad = a.latitude * .pi / 180.0
        let kx = 111_412.84 * cos(latRad)
        let ky = 111_132.92
        let px = (p.longitude - a.longitude) * kx
        let py = (p.latitude - a.latitude) * ky
        let bx = (b.longitude - a.longitude) * kx
        let by = (b.latitude - a.latitude) * ky
        let lenSq = bx * bx + by * by
        if lenSq < 1e-6 { return hypot(px, py) }
        let t = max(0.0, min(1.0, (px * bx + py * by) / lenSq))
        let projX = t * bx
        let projY = t * by
        return hypot(px - projX, py - projY)
    }

    public static func pointToFeatureDistanceMeters(_ p: SkiCoordinate, feature: SkiFeature) -> Double {
        var best = Double.greatestFiniteMagnitude
        for line in feature.polylines {
            if line.count == 1 {
                best = min(best, distanceMeters(p, line[0]))
                continue
            }
            for i in 0..<(line.count - 1) {
                let d = pointToSegmentDistanceMeters(p, line[i], line[i + 1])
                if d < best { best = d }
            }
        }
        return best
    }

    public func nearestFeature(
        to coord: SkiCoordinate,
        kind: SkiFeatureKind,
        maxDistanceMeters: Double = 60.0
    ) -> (feature: SkiFeature, distanceMeters: Double)? {
        let pool = kind == .lift ? map.lifts : map.runs
        var bestFeature: SkiFeature?
        var bestDist = maxDistanceMeters
        for f in pool {
            let d = Self.pointToFeatureDistanceMeters(coord, feature: f)
            if d < bestDist {
                bestDist = d
                bestFeature = f
            }
        }
        guard let matched = bestFeature else { return nil }
        return (matched, bestDist)
    }

    public func nearestLift(to coord: SkiCoordinate, maxDistanceMeters: Double = 55.0) -> (feature: SkiFeature, distanceMeters: Double)? {
        nearestFeature(to: coord, kind: .lift, maxDistanceMeters: maxDistanceMeters)
    }

    public func nearestRun(to coord: SkiCoordinate, maxDistanceMeters: Double = 75.0) -> (feature: SkiFeature, distanceMeters: Double)? {
        nearestFeature(to: coord, kind: .run, maxDistanceMeters: maxDistanceMeters)
    }

    /// Matches a recorded track segment against all features of kind, preferring named features
    /// with the highest fraction of points within inlierThresholdMeters and lowest median distance.
    public func matchSegment(
        coordinates: [SkiCoordinate],
        kind: SkiFeatureKind,
        inlierThresholdMeters: Double = 65.0
    ) -> SkiMatchResult? {
        guard !coordinates.isEmpty else { return nil }
        let strideStep = max(1, coordinates.count / 25)
        let sampled = Swift.stride(from: 0, to: coordinates.count, by: strideStep).map { coordinates[$0] }
        let pool = kind == .lift ? map.lifts : map.runs

        var best: SkiMatchResult?
        var bestScore = -Double.greatestFiniteMagnitude

        for feature in pool {
            var distances: [Double] = []
            distances.reserveCapacity(sampled.count)
            var inliers = 0
            for pt in sampled {
                let d = Self.pointToFeatureDistanceMeters(pt, feature: feature)
                distances.append(d)
                if d <= inlierThresholdMeters { inliers += 1 }
            }
            guard inliers > 0 else { continue }
            distances.sort()
            let median = distances[distances.count / 2]
            let fraction = Double(inliers) / Double(sampled.count)
            guard fraction >= 0.35, median <= inlierThresholdMeters * 1.25 else { continue }
            let namedBonus = feature.name.hasPrefix("Unnamed") ? -0.15 : 0.0
            let score = fraction * 100.0 - median * 0.4 + namedBonus * 100.0
            if score > bestScore {
                bestScore = score
                best = SkiMatchResult(feature: feature, medianDistanceMeters: median, inlierFraction: fraction)
            }
        }
        return best
    }
}

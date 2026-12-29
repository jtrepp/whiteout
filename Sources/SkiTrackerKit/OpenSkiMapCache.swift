import Foundation

/// Fetches OpenStreetMap / OpenSkiMap trail and lift geometry via Overpass API
/// and caches each resort's GeoJSON on-device for instant offline reuse.
public final class OpenSkiMapCache: Sendable {
    public let cacheDirectory: URL
    public static let overpassURL = URL(string: "https://overpass-api.de/api/interpreter")!
    public static let userAgent = "Whiteout/1.0 (https://github.com/jtrepp/whiteout)"

    public init(cacheDirectory: URL? = nil) {
        if let cacheDirectory {
            self.cacheDirectory = cacheDirectory
        } else {
            let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            self.cacheDirectory = base.appendingPathComponent("whiteout-resort-maps", isDirectory: true)
        }
    }

    public func cacheFileURL(for resortID: String) -> URL {
        let safe = resortID.replacingOccurrences(of: "/", with: "_")
        return cacheDirectory.appendingPathComponent("\(safe).geojson")
    }

    public func loadCached(resortID: String) -> SkiResortMap? {
        let url = cacheFileURL(for: resortID)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? SkiResortMap.decode(from: data)
    }

    public func save(_ map: SkiResortMap, resortID: String) throws {
        try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        let data = try map.encodeToGeoJSON()
        try data.write(to: cacheFileURL(for: resortID), options: .atomic)
    }

    /// Loads from on-device cache first, falling back to bundled offline GeoJSON (Stevens Pass),
    /// and otherwise fetches fresh OSM/OpenSkiMap data via Overpass and caches it.
    public func loadOrFetch(
        resort: SkiResort,
        forceRefresh: Bool = false,
        session: URLSession = .shared
    ) async throws -> SkiResortMap {
        if !forceRefresh, let cached = loadCached(resortID: resort.id) {
            return cached
        }
        if !forceRefresh, resort.isBundledOffline, resort.id == "stevens-pass" {
            if let bundled = try? SkiResortMap.loadBundledStevensPass() {
                return bundled
            }
        }
        let fetched = try await fetchFromOverpass(resort: resort, session: session)
        try? save(fetched, resortID: resort.id)
        return fetched
    }

    public func fetchFromOverpass(
        resort: SkiResort,
        session: URLSession = .shared
    ) async throws -> SkiResortMap {
        guard resort.bbox.count == 4 else {
            throw SkiMapError.resourceNotFound("Invalid bbox for \(resort.name)")
        }
        let minLon = resort.bbox[0]
        let minLat = resort.bbox[1]
        let maxLon = resort.bbox[2]
        let maxLat = resort.bbox[3]
        let query = """
        [out:json][timeout:20];
        (
          way["piste:type"="downhill"](\(minLat),\(minLon),\(maxLat),\(maxLon));
          way["aerialway"~"chair_lift|gondola|cable_car|mixed_lift|drag_lift|t-bar|j-bar|platter|magic_carpet|rope_tow"](\(minLat),\(minLon),\(maxLat),\(maxLon));
        );
        out tags geom;
        """
        var request = URLRequest(url: Self.overpassURL)
        request.httpMethod = "POST"
        request.timeoutInterval = 25
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        request.httpBody = "data=\(encoded)".data(using: .utf8)

        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw NSError(
                domain: "OpenSkiMapCache",
                code: http.statusCode,
                userInfo: [NSLocalizedDescriptionKey: "Overpass HTTP \(http.statusCode)"]
            )
        }
        return try Self.parseOverpassJSON(data: data, resort: resort)
    }

    public static func parseOverpassJSON(data: Data, resort: SkiResort) throws -> SkiResortMap {
        struct OverpassResponse: Decodable {
            struct Element: Decodable {
                struct Point: Decodable {
                    let lat: Double
                    let lon: Double
                }
                let type: String
                let id: Int64
                let tags: [String: String]?
                let geometry: [Point]?
            }
            let elements: [Element]
        }

        let decoded = try JSONDecoder().decode(OverpassResponse.self, from: data)
        var runs: [SkiFeature] = []
        var lifts: [SkiFeature] = []

        for element in decoded.elements {
            guard element.type == "way",
                  let geom = element.geometry, geom.count >= 2,
                  let tags = element.tags else { continue }

            let coords = geom.map { SkiCoordinate(latitude: $0.lat, longitude: $0.lon) }

            if let aerialway = tags["aerialway"] {
                let name = tags["name"] ?? tags["ref"] ?? "Unnamed Lift"
                lifts.append(SkiFeature(
                    id: "osm-lift-\(element.id)",
                    kind: .lift,
                    name: name,
                    difficulty: .lift,
                    liftType: aerialway,
                    polylines: [coords]
                ))
            } else if tags["piste:type"] == "downhill" {
                let name = tags["piste:name"] ?? tags["name"] ?? tags["ref"] ?? "Unnamed Run"
                let diff = mapDifficulty(tags["piste:difficulty"])
                runs.append(SkiFeature(
                    id: "osm-run-\(element.id)",
                    kind: .run,
                    name: name,
                    difficulty: diff,
                    liftType: nil,
                    polylines: [coords]
                ))
            }
        }

        let metadata = SkiResortMetadata(
            resort: resort.name,
            source: "OpenStreetMap / OpenSkiMap",
            runCount: runs.count,
            liftCount: lifts.count,
            bbox: resort.bbox
        )
        return SkiResortMap(metadata: metadata, runs: runs, lifts: lifts)
    }

    private static func mapDifficulty(_ raw: String?) -> SkiDifficulty {
        switch raw?.lowercased() {
        case "novice": return .novice
        case "easy": return .easy
        case "intermediate": return .intermediate
        case "advanced": return .advanced
        case "expert": return .expert
        case "freeride", "extreme": return .freeride
        default: return .unknown
        }
    }
}

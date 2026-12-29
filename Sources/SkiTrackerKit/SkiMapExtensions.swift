import Foundation

public extension SkiFeature {
    /// Representative midpoint coordinate for map label placement.
    var midpoint: SkiCoordinate? {
        guard let line = polylines.first, !line.isEmpty else { return nil }
        return line[line.count / 2]
    }
}

public extension SkiResortMap {
    /// Center coordinate derived from metadata bbox, or averaged from features.
    var centerCoordinate: SkiCoordinate? {
        if metadata.bbox.count == 4 {
            let lon = (metadata.bbox[0] + metadata.bbox[2]) * 0.5
            let lat = (metadata.bbox[1] + metadata.bbox[3]) * 0.5
            return SkiCoordinate(latitude: lat, longitude: lon)
        }
        let points = allFeatures.compactMap(\.midpoint)
        guard !points.isEmpty else { return nil }
        let lat = points.map(\.latitude).reduce(0, +) / Double(points.count)
        let lon = points.map(\.longitude).reduce(0, +) / Double(points.count)
        return SkiCoordinate(latitude: lat, longitude: lon)
    }

    /// Encodes the resort map back into Whiteout's GeoJSON format for on-device caching.
    func encodeToGeoJSON() throws -> Data {
        struct OutCollection: Encodable {
            let type = "FeatureCollection"
            let metadata: SkiResortMetadata
            let features: [OutFeature]
        }
        struct OutFeature: Encodable {
            let type = "Feature"
            let properties: OutProps
            let geometry: OutGeom
        }
        struct OutProps: Encodable {
            let id: String
            let kind: String
            let name: String
            let difficulty: String
            let liftType: String?
        }
        struct OutGeom: Encodable {
            let type: String
            let coordinates: [[[Double]]]
        }

        let encodedFeatures: [OutFeature] = allFeatures.map { feature in
            let lines = feature.polylines.map { line in
                line.map { coord -> [Double] in
                    if let elev = coord.elevationMeters {
                        return [coord.longitude, coord.latitude, elev]
                    }
                    return [coord.longitude, coord.latitude]
                }
            }
            return OutFeature(
                properties: OutProps(
                    id: feature.id,
                    kind: feature.kind.rawValue,
                    name: feature.name,
                    difficulty: feature.difficulty.rawValue,
                    liftType: feature.liftType
                ),
                geometry: OutGeom(type: "MultiLineString", coordinates: lines)
            )
        }

        let collection = OutCollection(metadata: metadata, features: encodedFeatures)
        return try JSONEncoder().encode(collection)
    }
}

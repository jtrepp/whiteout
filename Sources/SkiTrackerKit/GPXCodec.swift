import Foundation

/// GPX 1.1 parser & exporter supporting standard Slopes/Strava GPX files plus optional
/// baro relative altitude extensions for deterministic replay testing.
public enum GPXCodec {
    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoFallback: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    public static func exportGPX(session: SkiSessionSummary) -> String {
        var lines: [String] = []
        lines.append(#"<?xml version="1.0" encoding="UTF-8"?>"#)
        lines.append(#"<gpx version="1.1" creator="Whiteout" xmlns="http://www.topografix.com/GPX/1/1">"#)
        lines.append("  <trk>")
        lines.append("    <name>\(escapeXML(session.resortName)) Ski Day</name>")
        lines.append("    <trkseg>")
        for s in session.samples {
            let lat = String(format: "%.6f", s.latitude)
            let lon = String(format: "%.6f", s.longitude)
            let ele = String(format: "%.2f", s.altitudeMeters)
            let ts = isoFallback.string(from: s.timestamp)
            var ext = ""
            if let baro = s.relativeBaroMeters {
                ext += String(format: "<baro>%.2f</baro>", baro)
            }
            ext += String(format: "<speed>%.2f</speed>", s.speedMetersPerSecond)
            lines.append("      <trkpt lat=\"\(lat)\" lon=\"\(lon)\"><ele>\(ele)</ele><time>\(ts)</time><extensions>\(ext)</extensions></trkpt>")
        }
        lines.append("    </trkseg>")
        lines.append("  </trk>")
        lines.append("</gpx>")
        return lines.joined(separator: "\n")
    }

    public static func parseGPX(_ data: Data) throws -> [SkiTelemetrySample] {
        let parser = GPXParserDelegate()
        let xml = XMLParser(data: data)
        xml.delegate = parser
        guard xml.parse() else {
            throw xml.parserError ?? NSError(domain: "GPXCodec", code: 1, userInfo: [NSLocalizedDescriptionKey: "Invalid GPX XML"])
        }
        return parser.finalizeSamples()
    }

    public static func parseGPX(_ text: String) throws -> [SkiTelemetrySample] {
        try parseGPX(Data(text.utf8))
    }

    static func parseISO8601(_ str: String) -> Date? {
        isoFormatter.date(from: str) ?? isoFallback.date(from: str)
    }

    private static func escapeXML(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
}

private final class GPXParserDelegate: NSObject, XMLParserDelegate {
    private struct RawPoint {
        var lat: Double
        var lon: Double
        var ele: Double = 0
        var time: Date?
        var baro: Double?
        var speed: Double?
        var accuracy: Double?
    }

    private var points: [RawPoint] = []
    private var current: RawPoint?
    private var buffer = ""

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        buffer = ""
        if elementName == "trkpt",
           let latStr = attributeDict["lat"], let lat = Double(latStr),
           let lonStr = attributeDict["lon"], let lon = Double(lonStr) {
            current = RawPoint(lat: lat, lon: lon)
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        buffer += string
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let trimmed = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
        // Namespace prefixes are kept when namespace processing is off (Slopes writes gpxtpx:speed, slopes:accuracy_horizontal).
        let local = elementName.split(separator: ":").last.map(String.init) ?? elementName
        switch local {
        case "ele":
            current?.ele = Double(trimmed) ?? 0
        case "time":
            current?.time = GPXCodec.parseISO8601(trimmed)
        case "baro":
            current?.baro = Double(trimmed)
        case "speed":
            current?.speed = Double(trimmed)
        case "accuracy_horizontal":
            current?.accuracy = Double(trimmed)
        case "trkpt":
            if let pt = current { points.append(pt) }
            current = nil
        default:
            break
        }
        buffer = ""
    }

    func finalizeSamples() -> [SkiTelemetrySample] {
        var out: [SkiTelemetrySample] = []
        out.reserveCapacity(points.count)
        let baseDate = Date(timeIntervalSince1970: 1_766_850_000)
        for i in 0..<points.count {
            let pt = points[i]
            let ts = pt.time ?? baseDate.addingTimeInterval(Double(i) * 2.0)
            var speed = pt.speed
            if speed == nil, i > 0, let prev = out.last {
                let dt = ts.timeIntervalSince(prev.timestamp)
                if dt > 0 {
                    let dist = SkiMapMatcher.distanceMeters(
                        prev.coordinate,
                        SkiCoordinate(latitude: pt.lat, longitude: pt.lon, elevationMeters: pt.ele)
                    )
                    speed = dist / dt
                }
            }
            out.append(SkiTelemetrySample(
                timestamp: ts,
                latitude: pt.lat,
                longitude: pt.lon,
                altitudeMeters: pt.ele,
                relativeBaroMeters: pt.baro,
                speedMetersPerSecond: speed ?? 0,
                horizontalAccuracy: pt.accuracy ?? 8.0
            ))
        }
        return TrackCleaner.clean(out)
    }
}

public struct SkiReplayResult: Equatable, Sendable {
    public var summary: SkiSessionSummary
    public var transitions: [SkiStateTransition]
}

public enum SkiReplayHarness {
    public static func replay(
        samples: [SkiTelemetrySample],
        map: SkiResortMap?,
        config: SkiStateMachineConfig = SkiStateMachineConfig(),
        resortName: String = "Stevens Pass"
    ) -> SkiReplayResult {
        let matcher = map.map { SkiMapMatcher(map: $0) }
        let fsm = SkiStateMachine(config: config, matcher: matcher)
        for sample in samples {
            fsm.ingest(sample)
        }
        let summary = fsm.finishSession(resortName: resortName)
        return SkiReplayResult(summary: summary, transitions: fsm.transitions)
    }

    public static func replayGPX(
        _ data: Data,
        map: SkiResortMap?,
        config: SkiStateMachineConfig = SkiStateMachineConfig(),
        resortName: String = "Stevens Pass"
    ) throws -> SkiReplayResult {
        let samples = try GPXCodec.parseGPX(data)
        return replay(samples: samples, map: map, config: config, resortName: resortName)
    }
}

import Foundation

/// Cleans GPS-only GPX traces (such as Slopes exports) before replay.
/// Live barometer traces are left alone: samples carrying `relativeBaroMeters` skip elevation repair.
enum TrackCleaner {
    /// Drop fixes whose reported horizontal accuracy is worse than this (meters).
    static let maxHorizontalAccuracy = 80.0
    /// A jump faster than this between consecutive fixes is a GPS teleport (~72 mph).
    static let maxPlausibleSpeedMPS = 32.0
    /// An elevation drop steeper than this (meters, and meters/second) is treated as a GPS altitude glitch.
    static let glitchDropMeters = 40.0
    static let glitchDropRateMPS = 5.0

    static func clean(_ input: [SkiTelemetrySample]) -> [SkiTelemetrySample] {
        var out: [SkiTelemetrySample] = []
        out.reserveCapacity(input.count)
        for sample in input {
            if sample.horizontalAccuracy > maxHorizontalAccuracy { continue }
            if let last = out.last {
                if sample.timestamp <= last.timestamp { continue }
                let dt = sample.timestamp.timeIntervalSince(last.timestamp)
                let d = SkiMapMatcher.distanceMeters(last.coordinate, sample.coordinate)
                if dt > 0, d / dt > maxPlausibleSpeedMPS { continue }
            }
            out.append(sample)
        }
        guard out.count >= 3 else { return out }
        let hasBaro = out.contains { $0.relativeBaroMeters != nil }
        if !hasBaro {
            repairElevationGlitches(&out)
            for i in out.indices { out[i].repairedAltitudeMeters = out[i].altitudeMeters }
            medianSmoothElevation(&out)
        }
        rejectIsolatedSpeedSpikes(&out)
        return out
    }

    /// Repairs GPS altitude collapses (common at lift unload) that rebound, either quickly
    /// or by slowly climbing back to a local peak before the real descent resumes.
    static func repairElevationGlitches(_ pts: inout [SkiTelemetrySample]) {
        let n = pts.count
        var i = 1
        while i < n - 1 {
            let dt = max(pts[i].timestamp.timeIntervalSince(pts[i - 1].timestamp), 1)
            let drop = pts[i - 1].altitudeMeters - pts[i].altitudeMeters
            if drop > glitchDropMeters && drop > glitchDropRateMPS * dt {
                let pre = pts[i - 1].altitudeMeters
                var end: Int?
                var j = i + 1
                while j < n && pts[j].timestamp.timeIntervalSince(pts[i].timestamp) <= 12 {
                    if pts[j].altitudeMeters >= pre - max(20, 0.25 * drop) { end = j; break }
                    j += 1
                }
                if end == nil {
                    var limit = i
                    while limit < n && pts[limit].timestamp.timeIntervalSince(pts[i].timestamp) <= 120 { limit += 1 }
                    var mn = i
                    var k = i
                    while k < n && pts[k].timestamp.timeIntervalSince(pts[i].timestamp) <= 20 {
                        if pts[k].altitudeMeters < pts[mn].altitudeMeters { mn = k }
                        k += 1
                    }
                    var peak = mn
                    k = mn + 1
                    while k < limit {
                        if pts[k].altitudeMeters >= pts[peak].altitudeMeters {
                            peak = k
                        } else if pts[peak].altitudeMeters - pts[k].altitudeMeters > 8 {
                            break
                        }
                        k += 1
                    }
                    let rebound = pts[peak].altitudeMeters - pts[mn].altitudeMeters
                    if peak > mn && rebound > max(30, 0.5 * drop) { end = peak }
                }
                if let end, end > i {
                    let a = i - 1
                    let span = pts[end].timestamp.timeIntervalSince(pts[a].timestamp)
                    if span > 0 {
                        for q in (a + 1)..<end {
                            let f = pts[q].timestamp.timeIntervalSince(pts[a].timestamp) / span
                            pts[q].altitudeMeters = pts[a].altitudeMeters + (pts[end].altitudeMeters - pts[a].altitudeMeters) * f
                        }
                    }
                    i = max(end, i + 1)
                    continue
                }
            }
            i += 1
        }
    }

    static func medianSmoothElevation(_ pts: inout [SkiTelemetrySample]) {
        let eles = pts.map(\.altitudeMeters)
        for i in pts.indices {
            let lo = max(0, i - 2)
            let hi = min(pts.count, i + 3)
            let window = eles[lo..<hi].sorted()
            pts[i].altitudeMeters = window[window.count / 2]
        }
    }

    /// Replaces an isolated speed spike (faster than ~49 mph and far above both neighbors) with the neighbor median.
    static func rejectIsolatedSpeedSpikes(_ pts: inout [SkiTelemetrySample]) {
        guard pts.count >= 3 else { return }
        let speeds = pts.map(\.speedMetersPerSecond)
        for i in 1..<(pts.count - 1) {
            let s = speeds[i]
            guard s > 22 else { continue }
            let neighbor = max(speeds[i - 1], speeds[i + 1])
            if s > neighbor * 1.6 {
                pts[i].speedMetersPerSecond = (speeds[i - 1] + speeds[i + 1]) / 2
            }
        }
    }
}


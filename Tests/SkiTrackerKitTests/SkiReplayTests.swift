import Foundation
import XCTest
@testable import SkiTrackerKit

final class SkiReplayTests: XCTestCase {
    private var map: SkiResortMap!

    override func setUpWithError() throws {
        map = try SkiResortMap.loadBundledStevensPass()
    }

    func testBundledStevensPassGeoJSONLoads() {
        XCTAssertEqual(map.metadata.resort, "Stevens Pass")
        XCTAssertGreaterThanOrEqual(map.runs.count, 115)
        XCTAssertEqual(map.lifts.count, 14)
        XCTAssertTrue(map.lifts.contains(where: { $0.name == "Hogsback Express" }))
        XCTAssertTrue(map.lifts.contains(where: { $0.name == "Daisy" }))
        XCTAssertTrue(map.runs.contains(where: { $0.name == "Blue Trail" }))
        XCTAssertTrue(map.runs.contains(where: { $0.name == "Easy Street" }))
    }

    func testFullStevensPassDayWithMidLiftStopAndCatTrack() throws {
        let hogsback = try XCTUnwrap(map.lifts.first(where: { $0.name == "Hogsback Express" }))
        let blueTrail = try XCTUnwrap(map.runs.first(where: { $0.name == "Blue Trail" }))
        let daisy = try XCTUnwrap(map.lifts.first(where: { $0.name == "Daisy" }))
        let easyStreet = try XCTUnwrap(map.runs.first(where: { $0.name == "Easy Street" && $0.polylines[0].count >= 15 }))

        var samples: [SkiTelemetrySample] = []
        let start = Date(timeIntervalSince1970: 1_766_854_800) // 9:00 AM PT
        var t = start
        let baseEle = 1239.2
        var curBaro = 0.0

        func appendIdle(at coord: SkiCoordinate, seconds: Int) {
            for _ in stride(from: 0, to: seconds, by: 2) {
                samples.append(SkiTelemetrySample(
                    timestamp: t,
                    latitude: coord.latitude,
                    longitude: coord.longitude,
                    altitudeMeters: baseEle + curBaro,
                    relativeBaroMeters: curBaro,
                    speedMetersPerSecond: 0.2
                ))
                t = t.addingTimeInterval(2)
            }
        }

        func appendPolyline(_ line: [SkiCoordinate], durationSeconds: Double, stopAtMidpointSeconds: Int = 0, catTrackAtMidpointSeconds: Int = 0) {
            let stepCount = Int(durationSeconds / 2.0)
            let mid = stepCount / 2
            for i in 0...stepCount {
                let frac = Double(i) / Double(stepCount)
                let pt = interpolate(line, fraction: frac)
                let nextFrac = min(1.0, Double(i + 1) / Double(stepCount))
                let nextPt = interpolate(line, fraction: nextFrac)
                let dist = SkiMapMatcher.distanceMeters(pt, nextPt)
                let speed = max(2.5, dist / 2.0)
                let ele = pt.elevationMeters ?? (baseEle + curBaro)
                curBaro = ele - baseEle
                samples.append(SkiTelemetrySample(
                    timestamp: t,
                    latitude: pt.latitude,
                    longitude: pt.longitude,
                    altitudeMeters: ele,
                    relativeBaroMeters: curBaro,
                    speedMetersPerSecond: speed
                ))
                t = t.addingTimeInterval(2)

                if i == mid && stopAtMidpointSeconds > 0 {
                    // Brief mid-lift stop: 30s stationary on the chair — must NOT end the lift!
                    for _ in stride(from: 0, to: stopAtMidpointSeconds, by: 2) {
                        samples.append(SkiTelemetrySample(
                            timestamp: t,
                            latitude: pt.latitude,
                            longitude: pt.longitude,
                            altitudeMeters: ele,
                            relativeBaroMeters: curBaro,
                            speedMetersPerSecond: 0.0
                        ))
                        t = t.addingTimeInterval(2)
                    }
                }

                if i == mid && catTrackAtMidpointSeconds > 0 {
                    // Flat cat track: 20s gliding at 3.5 m/s with 0 vertical change — must NOT end the run!
                    for _ in stride(from: 0, to: catTrackAtMidpointSeconds, by: 2) {
                        samples.append(SkiTelemetrySample(
                            timestamp: t,
                            latitude: pt.latitude,
                            longitude: pt.longitude,
                            altitudeMeters: ele,
                            relativeBaroMeters: curBaro,
                            speedMetersPerSecond: 3.5
                        ))
                        t = t.addingTimeInterval(2)
                    }
                }
            }
        }

        // 1. Lodge idle
        appendIdle(at: hogsback.polylines[0][0], seconds: 40)
        // 2. Ride Hogsback Express (240s) with 30s mid-lift stop
        appendPolyline(hogsback.polylines[0], durationSeconds: 240, stopAtMidpointSeconds: 30)
        // 3. Brief 10s ski-off at top
        appendIdle(at: blueTrail.polylines[0][0], seconds: 10)
        // 4. Ski Blue Trail (110s) with 20s flat cat-track
        appendPolyline(blueTrail.polylines[0], durationSeconds: 110, catTrackAtMidpointSeconds: 20)
        // 5. Base idle (50s)
        appendIdle(at: daisy.polylines[0][0], seconds: 50)
        // 6. Ride Daisy (140s)
        appendPolyline(daisy.polylines[0], durationSeconds: 140)
        // 7. Ski Easy Street (80s)
        appendPolyline(easyStreet.polylines[0], durationSeconds: 80)
        // 8. Final lodge idle (50s)
        appendIdle(at: easyStreet.polylines[0].last!, seconds: 50)

        let result = SkiReplayHarness.replay(samples: samples, map: map)
        let summary = result.summary

        XCTAssertEqual(summary.liftCount, 2, "Expected 2 lifts, got \(summary.liftCount). Transitions: \(result.transitions)")
        XCTAssertEqual(summary.runCount, 2, "Expected 2 runs, got \(summary.runCount). Transitions: \(result.transitions)")

        XCTAssertEqual(summary.lifts[0].matchedName, "Hogsback Express")
        XCTAssertEqual(summary.lifts[1].matchedName, "Daisy")
        XCTAssertEqual(summary.runs[0].matchedName, "Blue Trail")
        XCTAssertEqual(summary.runs[1].matchedName, "Easy Street")

        // Expected vertical: Blue Trail (~228m) + Easy Street (~93m) = ~321m (~1053 ft)
        XCTAssertGreaterThan(summary.totalVerticalFeet, 850)
        XCTAssertLessThan(summary.totalVerticalFeet, 1200)

        // GPX round-trip must produce identical segmentation
        let gpx = GPXCodec.exportGPX(session: summary)
        let replayed = try SkiReplayHarness.replayGPX(Data(gpx.utf8), map: map)
        XCTAssertEqual(replayed.summary.runCount, 2)
        XCTAssertEqual(replayed.summary.liftCount, 2)
        XCTAssertEqual(replayed.summary.runs.map(\.matchedName), summary.runs.map(\.matchedName))
        XCTAssertEqual(replayed.summary.totalVerticalFeet, summary.totalVerticalFeet, accuracy: 5.0)
    }

    func testDutyCycleModeFollowsState() {
        let fsm = SkiStateMachine(matcher: SkiMapMatcher(map: map))
        XCTAssertEqual(fsm.dutyCycleMode, .coarseLiftOrIdle)

        let base = Date(timeIntervalSince1970: 1_766_854_800)
        for i in 0...15 {
            fsm.ingest(SkiTelemetrySample(
                timestamp: base.addingTimeInterval(Double(i) * 2),
                latitude: 47.736 - Double(i) * 0.0001,
                longitude: -121.097 + Double(i) * 0.0001,
                altitudeMeters: 1470 - Double(i) * 3.0,
                relativeBaroMeters: -Double(i) * 3.0,
                speedMetersPerSecond: 9.0
            ))
        }
        XCTAssertEqual(fsm.state, .run)
        XCTAssertEqual(fsm.dutyCycleMode, .highAccuracyRun)
    }

    private func interpolate(_ line: [SkiCoordinate], fraction: Double) -> SkiCoordinate {
        guard line.count >= 2 else { return line[0] }
        let clamped = max(0.0, min(1.0, fraction))
        let pos = clamped * Double(line.count - 1)
        let idx = min(line.count - 2, Int(floor(pos)))
        let t = pos - Double(idx)
        let a = line[idx], b = line[idx + 1]
        let lat = a.latitude + (b.latitude - a.latitude) * t
        let lon = a.longitude + (b.longitude - a.longitude) * t
        let ele: Double?
        if let ea = a.elevationMeters, let eb = b.elevationMeters {
            ele = ea + (eb - ea) * t
        } else {
            ele = a.elevationMeters ?? b.elevationMeters
        }
        return SkiCoordinate(latitude: lat, longitude: lon, elevationMeters: ele)
    }
}

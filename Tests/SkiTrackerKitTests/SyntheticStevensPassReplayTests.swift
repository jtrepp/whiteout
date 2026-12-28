import Foundation
import XCTest
@testable import SkiTrackerKit

/// Replays a synthetic Stevens Pass day built from the bundled OpenSkiData lift and run
/// geometry (see scripts/make_synthetic_fixture.py). The fixture is not a recorded GPS track.
final class SyntheticStevensPassReplayTests: XCTestCase {
    private func loadFixture() throws -> Data {
        let url = Bundle.module.url(forResource: "synthetic_stevens_pass_day", withExtension: "gpx", subdirectory: "Fixtures")
            ?? Bundle.module.url(forResource: "synthetic_stevens_pass_day", withExtension: "gpx")
        return try Data(contentsOf: try XCTUnwrap(url, "Synthetic fixture missing"))
    }

    func testSyntheticStevensPassDaySegmentsLiftsAndRuns() throws {
        let map = try SkiResortMap.loadBundledStevensPass()
        let result = try SkiReplayHarness.replayGPX(try loadFixture(), map: map)
        let s = result.summary

        // Plan: Brooks/Broadway, Brooks/Brennan's Trail, Hogsback/Blue Trail,
        // Hogsback/Haagen Hill, Tye Mill/Gun Tower.
        XCTAssertEqual(s.liftCount, 5, "Transitions: \(result.transitions)")
        XCTAssertEqual(s.runCount, 5, "Transitions: \(result.transitions)")

        XCTAssertEqual(s.lifts.compactMap(\.matchedName), [
            "Brooks Express", "Brooks Express", "Hogsback Express", "Hogsback Express", "Tye Mill",
        ])
        XCTAssertEqual(s.runs.compactMap(\.matchedName), [
            "Broadway", "Brennan's Trail", "Blue Trail", "Haagen Hill", "Gun Tower",
        ])

        // Vertical drop: each run descends, and the day total matches the sum of the runs.
        for run in s.runs {
            XCTAssertGreaterThan(run.verticalFeet, 250, "Run \(run.matchedName ?? "?") should descend")
        }
        XCTAssertEqual(s.totalVerticalFeet, s.runs.map(\.verticalFeet).reduce(0, +), accuracy: 1)
        XCTAssertEqual(s.totalVerticalFeet, 3_380, accuracy: 150)
        XCTAssertGreaterThan(s.totalDownhillDistanceMiles, 2.5)
        XCTAssertLessThan(s.totalDownhillDistanceMiles, 4.5)
    }

    func testSyntheticFixtureSpeedSpikeIsClamped() throws {
        let data = try loadFixture()
        let text = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertTrue(text.contains("<gpxtpx:speed>45.00</gpxtpx:speed>"), "Fixture should carry one isolated speed spike")

        let map = try SkiResortMap.loadBundledStevensPass()
        let s = try SkiReplayHarness.replayGPX(data, map: map).summary
        // 45 m/s is about 100 mph; the cleaner must drop it so top speed stays at the 9 m/s ski speed.
        XCTAssertEqual(s.maxSpeedMPH, 9.0 * 2.236936, accuracy: 0.5)
        XCTAssertLessThan(s.maxSpeedMPH, 25)
        for run in s.runs {
            XCTAssertLessThan(run.maxSpeedMPS * 2.236936, 25, "Run \(run.matchedName ?? "?") top speed")
        }
    }

    func testSyntheticFixtureUsesOnlyGeneratedTimestamps() throws {
        let text = try XCTUnwrap(String(data: try loadFixture(), encoding: .utf8))
        XCTAssertTrue(text.contains("Not a real recording"))
        let times = text.components(separatedBy: "<time>").dropFirst().compactMap { $0.components(separatedBy: "</time>").first }
        XCTAssertGreaterThan(times.count, 1_000)
        XCTAssertTrue(times.allSatisfy { $0.hasPrefix("2026-01-15T") }, "Synthetic timestamps stay on the fixed generated date")
    }
}

import Foundation
import XCTest
@testable import SkiTrackerKit

final class MorningCheckAndSyncTests: XCTestCase {
    func testParseNWSFixture() throws {
        let json = #"""
        {
          "properties": {
            "temperature": { "uom": "wmoUnit:degC", "values": [
              { "validTime": "2026-12-27T14:00:00+00:00/PT5H", "value": -2.0 }
            ]},
            "windSpeed": { "uom": "wmoUnit:km_h-1", "values": [
              { "validTime": "2026-12-27T14:00:00+00:00/PT4H", "value": 16.0934 }
            ]},
            "snowfallAmount": { "uom": "wmoUnit:mm", "values": [
              { "validTime": "2026-12-27T14:00:00+00:00/PT6H", "value": 50.8 },
              { "validTime": "2026-12-28T16:00:00+00:00/PT6H", "value": 76.2 }
            ]},
            "snowLevel": { "uom": "wmoUnit:m", "values": [
              { "validTime": "2026-12-27T14:00:00+00:00/PT4H", "value": 1000.0 }
            ]},
            "probabilityOfPrecipitation": { "uom": "wmoUnit:percent", "values": [
              { "validTime": "2026-12-27T14:00:00+00:00/PT6H", "value": 80 }
            ]}
          }
        }
        """#
        let now = try XCTUnwrap(GPXCodec.parseISO8601("2026-12-27T15:00:00+00:00"))
        let nws = try MorningCheckFeeds.parseNWS(data: Data(json.utf8), now: now)
        XCTAssertEqual(nws.currentTempF ?? 0, 28.4, accuracy: 0.1)
        XCTAssertEqual(nws.windSpeedMPH ?? 0, 10.0, accuracy: 0.1)
        XCTAssertEqual(nws.snowfallNext24hInches, 2.0, accuracy: 0.05)
        XCTAssertEqual(nws.snowfallNext48hInches, 5.0, accuracy: 0.05)
        XCTAssertEqual(nws.snowLevelFeet ?? 0, 3280.84, accuracy: 1.0)
        XCTAssertEqual(nws.precipChancePercent, 80)
    }

    func testParseSNOTELFixture() throws {
        let json = #"""
        [{
          "stationTriplet": "791:WA:SNTL",
          "data": [
            { "stationElement": { "elementCode": "SNWD" }, "values": [
              { "date": "2026-12-25", "value": 55 },
              { "date": "2026-12-26", "value": 60 }
            ]},
            { "stationElement": { "elementCode": "WTEQ" }, "values": [
              { "date": "2026-12-26", "value": 18.4 }
            ]},
            { "stationElement": { "elementCode": "TOBS" }, "values": [
              { "date": "2026-12-26", "value": 28.6 }
            ]},
            { "stationElement": { "elementCode": "PREC" }, "values": [
              { "date": "2026-12-26", "value": 28.8 }
            ]}
          ]
        }]
        """#
        let report = try MorningCheckFeeds.parseSNOTEL(data: Data(json.utf8))
        XCTAssertEqual(report.stationId, "791:WA:SNTL")
        XCTAssertEqual(report.snowDepthInches, 60)
        XCTAssertEqual(report.snowDepth24hDeltaInches, 5)
        XCTAssertEqual(report.sweInches, 18.4)
        XCTAssertEqual(report.tempF, 28.6)
        XCTAssertEqual(report.seasonPrecipInches, 28.8)
    }

    func testParseNWACFixtureStripsHTML() throws {
        let json = #"""
        {
          "published_time": "2026-12-27T02:00:00+00:00",
          "bottom_line": "<p>Dangerous <strong>wind slabs</strong> above treeline.</p>",
          "danger": [
            { "lower": 2, "middle": 2, "upper": 3, "valid_day": "current" }
          ],
          "forecast_zone": [
            { "name": "Stevens Pass", "url": "https://nwac.us/forecasts/avalanche/stevens-pass" }
          ]
        }
        """#
        let nwac = try MorningCheckFeeds.parseNWAC(data: Data(json.utf8))
        XCTAssertEqual(nwac.zoneName, "Stevens Pass")
        XCTAssertEqual(nwac.upperDanger, .considerable)
        XCTAssertEqual(nwac.middleDanger, .moderate)
        XCTAssertEqual(nwac.lowerDanger, .moderate)
        XCTAssertEqual(nwac.maxDanger, .considerable)
        XCTAssertEqual(nwac.bottomLine, "Dangerous wind slabs above treeline.")
    }

    func testParseWSDOTFiltersOutLakeStevens() throws {
        let passJSON = #"""
        {
          "features": [{
            "attributes": {
              "PassName": "Stevens Pass US 2",
              "Elevation": 4061,
              "Weather": "Cloudy",
              "RoadCondition": "Compact snow and ice in places. ",
              "PublicMessage1": "Traction Tires Advised.",
              "PublicMessage2": "Traction Tires Advised."
            }
          }]
        }
        """#
        let camJSON = #"""
        {
          "features": [
            { "attributes": { "OBJECTID": 8062, "CameraTitle": "US 2 at MP 64.6: East Stevens Pass Summit", "ImageURL": "https://images.wsdot.wa.gov/nc/002vc06458.jpg", "CompassDirection": "W" }},
            { "attributes": { "OBJECTID": 8063, "CameraTitle": "US 2 at MP 64.3: West Stevens Pass - Ski Lodge", "ImageURL": "https://images.wsdot.wa.gov/nc/002vc06430.jpg", "CompassDirection": "W" }},
            { "attributes": { "OBJECTID": 10075, "CameraTitle": "SR 9 at MP 13.8: S Lake Stevens Rd", "ImageURL": "https://images.wsdot.wa.gov/nw/009vc01383.jpg", "CompassDirection": "S" }}
          ]
        }
        """#
        let report = try MorningCheckFeeds.parseWSDOT(passData: Data(passJSON.utf8), cameraData: Data(camJSON.utf8))
        XCTAssertEqual(report.passName, "Stevens Pass US 2")
        XCTAssertEqual(report.elevationFeet, 4061)
        XCTAssertEqual(report.cameras.count, 2)
        XCTAssertFalse(report.cameras.contains(where: { $0.title.contains("Lake Stevens") }))
    }

    func testHAESkiSyncDefaultsOffAndEncodesDownhillSnowSports() async throws {
        let defaultCfg = HAESkiSyncConfig()
        XCTAssertFalse(defaultCfg.isEnabled, "Workout sync MUST default to OFF")

        let now = Date(timeIntervalSince1970: 1_766_860_000)
        let seg = SkiSegment(kind: .run, startDate: now, endDate: now.addingTimeInterval(180), verticalMeters: 304.8, distanceMeters: 1609.344, maxSpeedMPS: 15.0, matchedName: "Blue Trail", matchedDifficulty: .intermediate)
        let session = SkiSessionSummary(startedAt: now, endedAt: now.addingTimeInterval(600), segments: [seg], samples: [], heartRateSamples: [SkiHeartRateSample(timestamp: now, bpm: 132)], activeCalories: 420)

        let uploaded = try await HAESkiSync.upload(session: session, config: defaultCfg)
        XCTAssertFalse(uploaded)

        let payload = HAESkiSync.buildPayload(from: session, timeZone: TimeZone(identifier: "America/Los_Angeles")!)
        let workout = try XCTUnwrap(payload.data.workouts.first)
        XCTAssertEqual(workout.name, "Downhill Skiing")
        XCTAssertEqual(workout.distanceDownhillSnowSports.qty, 1.0, accuracy: 0.01)
        XCTAssertEqual(workout.distanceDownhillSnowSports.units, "mi")
        XCTAssertEqual(workout.elevationDown.qty, 1000.0, accuracy: 1.0)
        XCTAssertEqual(workout.laps?.count, 1)
    }
}

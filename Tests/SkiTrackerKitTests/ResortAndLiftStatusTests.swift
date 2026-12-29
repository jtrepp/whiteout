import Foundation
import XCTest
@testable import SkiTrackerKit

final class ResortAndLiftStatusTests: XCTestCase {
    func testCatalogHasResortsAndNearestAutoDetect() {
        XCTAssertGreaterThanOrEqual(SkiResortCatalog.all.count, 20)

        // Near Crystal Mountain base
        let nearCrystal = SkiCoordinate(latitude: 46.938, longitude: -121.472)
        let match = SkiResortCatalog.nearestResort(to: nearCrystal)
        XCTAssertEqual(match?.resort.id, "crystal-mountain")
        XCTAssertLessThan(match?.distanceKM ?? 999, 2.0)

        // Near Zermatt (international)
        let nearZermatt = SkiCoordinate(latitude: 46.021, longitude: 7.750)
        XCTAssertEqual(SkiResortCatalog.nearestResort(to: nearZermatt)?.resort.id, "zermatt")

        // Middle of Pacific Ocean -> nil
        let ocean = SkiCoordinate(latitude: 30.0, longitude: -150.0)
        XCTAssertNil(SkiResortCatalog.nearestResort(to: ocean))
    }

    func testOverpassJSONParsesRunsAndLiftsAndRoundTripsCache() throws {
        let json = """
        {
          "elements": [
            {
              "type": "way",
              "id": 1001,
              "tags": {
                "aerialway": "chair_lift",
                "name": "Discovery Express"
              },
              "geometry": [
                { "lat": 46.935, "lon": -121.474 },
                { "lat": 46.939, "lon": -121.471 }
              ]
            },
            {
              "type": "way",
              "id": 2002,
              "tags": {
                "piste:type": "downhill",
                "piste:name": "Green Valley",
                "piste:difficulty": "intermediate"
              },
              "geometry": [
                { "lat": 46.942, "lon": -121.468 },
                { "lat": 46.938, "lon": -121.472 }
              ]
            }
          ]
        }
        """
        let resort = SkiResortCatalog.resort(id: "crystal-mountain")!
        let parsed = try OpenSkiMapCache.parseOverpassJSON(data: Data(json.utf8), resort: resort)
        XCTAssertEqual(parsed.lifts.count, 1)
        XCTAssertEqual(parsed.runs.count, 1)
        XCTAssertEqual(parsed.lifts.first?.name, "Discovery Express")
        XCTAssertEqual(parsed.runs.first?.name, "Green Valley")
        XCTAssertEqual(parsed.runs.first?.difficulty, .intermediate)

        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("whiteout-cache-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let cache = OpenSkiMapCache(cacheDirectory: tmpDir)
        try cache.save(parsed, resortID: resort.id)
        let loaded = cache.loadCached(resortID: resort.id)
        XCTAssertEqual(loaded?.runs.count, 1)
        XCTAssertEqual(loaded?.lifts.count, 1)
        XCTAssertEqual(loaded?.runs.first?.name, "Green Valley")
        XCTAssertEqual(loaded?.metadata.resort, "Crystal Mountain")
    }

    func testParseOpenMeteoForecast() throws {
        let json = """
        {
          "current": {
            "temperature_2m": 24.5,
            "wind_speed_10m": 12.3,
            "snowfall": 0.4,
            "weather_code": 73
          },
          "daily": {
            "snowfall_sum": [5.2, 3.1, 1.7],
            "temperature_2m_max": [29.0, 27.0, 31.0],
            "temperature_2m_min": [18.0, 16.0, 20.0],
            "precipitation_probability_max": [85, 60, 40]
          },
          "hourly": {
            "freezing_level_height": [1200.0, 1250.0]
          }
        }
        """
        let forecast = try MorningCheckFeeds.parseOpenMeteo(data: Data(json.utf8))
        XCTAssertEqual(forecast.currentTempF ?? 0, 24.5, accuracy: 0.01)
        XCTAssertEqual(forecast.windSpeedMPH ?? 0, 12.3, accuracy: 0.01)
        XCTAssertEqual(forecast.snowfallNext24hInches, 5.2, accuracy: 0.01)
        XCTAssertEqual(forecast.snowfallNext72hInches, 10.0, accuracy: 0.01)
        XCTAssertEqual(forecast.weatherSummary, "Snowfall")
        XCTAssertEqual(forecast.freezingLevelFeet ?? 0, 1200.0 * 3.28084, accuracy: 1.0)
    }

    func testParseMtnPowderLiftStatusAndWaitTime() throws {
        let json = """
        {
          "Name": "Crystal Mountain",
          "MountainAreas": [
            {
              "Name": "Lower Mountain",
              "Lifts": [
                {
                  "Id": 527,
                  "Name": "Discovery",
                  "Status": "Open",
                  "StatusEnglish": "open",
                  "LiftType": "Triple Chair",
                  "WaitTime": "6 min",
                  "WaitTimeString": "6 min"
                },
                {
                  "Id": 528,
                  "Name": "Mt. Rainier Gondola",
                  "Status": "Wind Hold",
                  "StatusEnglish": "hold",
                  "LiftType": "Gondola",
                  "WaitTime": "--",
                  "WaitTimeString": "--"
                },
                {
                  "Id": 529,
                  "Name": "Northway",
                  "Status": "Closed",
                  "StatusEnglish": "closed",
                  "LiftType": "Double Chair",
                  "WaitTime": "--"
                }
              ]
            }
          ]
        }
        """
        let snap = try LiftStatusService.parseMtnPowder(data: Data(json.utf8), resortID: "crystal-mountain")
        XCTAssertEqual(snap.lifts.count, 3)
        XCTAssertEqual(snap.openCount, 1)
        XCTAssertEqual(snap.holdCount, 1)
        XCTAssertEqual(snap.closedCount, 1)

        let discovery = LiftStatusService.match(featureName: "Discovery Express", in: snap)
        XCTAssertEqual(discovery?.status, .open)
        XCTAssertEqual(discovery?.waitMinutes, 6)
        XCTAssertEqual(discovery?.waitSource, .official)

        let gondola = LiftStatusService.match(featureName: "Mt. Rainier Gondola", in: snap)
        XCTAssertEqual(gondola?.status, .hold)
        XCTAssertNil(gondola?.waitMinutes)
    }

    func testParseLiftieFallbackStatus() throws {
        let json = """
        {
          "lifts": {
            "status": {
              "Hogsback": "open",
              "7th Heaven": "hold",
              "Tye Mill": "closed"
            }
          }
        }
        """
        let snap = try LiftStatusService.parseLiftie(data: Data(json.utf8), resortID: "stevens-pass")
        XCTAssertEqual(snap.lifts.count, 3)
        XCTAssertEqual(LiftStatusService.match(featureName: "Hogsback Express", in: snap)?.status, .open)
        XCTAssertEqual(LiftStatusService.match(featureName: "7th Heaven", in: snap)?.status, .hold)
    }

    func testObservedLiftWaitTimeEstimation() {
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        let run1 = SkiSegment(
            kind: .run, startDate: t0, endDate: t0.addingTimeInterval(300),
            verticalMeters: 300, distanceMeters: 1500, maxSpeedMPS: 15,
            matchedName: "Broadway", coordinates: []
        )
        // 5-minute queue wait before boarding Hogsback
        let lift1 = SkiSegment(
            kind: .lift, startDate: t0.addingTimeInterval(600), endDate: t0.addingTimeInterval(960),
            verticalMeters: 300, distanceMeters: 1200, maxSpeedMPS: 5,
            matchedName: "Hogsback Express", coordinates: []
        )
        let run2 = SkiSegment(
            kind: .run, startDate: t0.addingTimeInterval(1000), endDate: t0.addingTimeInterval(1300),
            verticalMeters: 300, distanceMeters: 1500, maxSpeedMPS: 16,
            matchedName: "Showcase", coordinates: []
        )
        // 40-minute lunch break before boarding Brooks -> should be ignored (> 25 min)
        let lift2 = SkiSegment(
            kind: .lift, startDate: t0.addingTimeInterval(3700), endDate: t0.addingTimeInterval(4000),
            verticalMeters: 250, distanceMeters: 1000, maxSpeedMPS: 4,
            matchedName: "Brooks", coordinates: []
        )

        let waits = LiftStatusService.estimateObservedWaitMinutes(from: [run1, lift1, run2, lift2])
        XCTAssertEqual(waits[LiftStatusService.normalize("Hogsback Express")], 5)
        XCTAssertNil(waits[LiftStatusService.normalize("Brooks")])
    }
}

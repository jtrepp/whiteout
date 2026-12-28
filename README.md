# Whiteout

Whiteout is a native ski-day tracker for iPhone (iOS 17+) with an optional Apple Watch companion (watchOS 10+). It splits a ski day into lifts, runs, and idle time, labels them against an offline Stevens Pass map, and shows vertical, distance, and speed. It works on an iPhone alone, so an Apple Watch is not required.

<p align="center">
  <img src="docs/screenshots/track.png" width="22%" alt="Track screen showing vertical, runs, current speed, and top speed">
  <img src="docs/screenshots/map.png" width="22%" alt="Stevens Pass trail and lift map">
  <img src="docs/screenshots/morning_check.png" width="22%" alt="Morning Check with SNOTEL, NWS, NWAC, and WSDOT conditions">
  <img src="docs/screenshots/day_summary.png" width="22%" alt="Day Summary with runs, vertical, distance, and a lift/run timeline">
</p>

The screenshots use in-app demo data.

## Features

- **iPhone-only tracking.** Duty-cycled `CLLocationManager` plus `CMAltimeter` detect lifts and runs and keep GPS use down while the phone stays in a pocket.
- **Optional Apple Watch companion.** Starts a downhill-skiing `HKWorkoutSession`, records heart rate, active energy, and snow-sports distance, and sends the workout to the iPhone with `WatchConnectivity`.
- **Offline Stevens Pass map.** 119 runs and 14 lifts clipped from [OpenSkiData](https://openskidata.org/) and drawn in MapKit. The same geometry labels each lift and run.
- **Morning Check.** Free public feeds: NWS forecast, USDA SNOTEL station 791, NWAC avalanche forecast, and WSDOT Stevens Pass road conditions and cameras.
- **GPX import and export.** Replay a GPX file, including Slopes and Strava exports, or export a recorded day.
- **Opt-in workout sync.** Off by default. When enabled, Whiteout posts a Health Auto Export (HAE) JSON workout to a server you configure. The default endpoint is the placeholder `https://your-server.example.com/v1/workouts`.

## Architecture

| Path | Role |
| --- | --- |
| `Sources/SkiTrackerKit` | Swift package with the state machine, track cleaner, map matcher, GPX codec, Morning Check parsers, and workout sync. Builds and tests on macOS. |
| `App` | SwiftUI iPhone app. |
| `WatchApp` | SwiftUI watchOS companion. |
| `project.yml` | [XcodeGen](https://github.com/yonaskolb/XcodeGen) spec for the iPhone app. |
| `project-watch.yml` | Same project, with the Watch app embedded in the iPhone app. |
| `scripts/clip_openskidata.py` | Rebuilds the bundled Stevens Pass GeoJSON from OpenSkiData. |
| `scripts/make_synthetic_fixture.py` | Regenerates the synthetic GPX replay fixture from the bundled map geometry. |

The replay tests use `Tests/SkiTrackerKitTests/Fixtures/synthetic_stevens_pass_day.gpx`, a generated track that follows published lift and trail lines. It is not a recording of a real ski day.

## Quick start

Requirements: macOS with Xcode 16 or later, and XcodeGen (`brew install xcodegen`).

```bash
swift test
xcodegen generate
xcodebuild -project Whiteout.xcodeproj -scheme Whiteout -destination 'platform=iOS Simulator,name=iPhone 18 Pro' build
```

To include the Watch app:

```bash
xcodegen generate --spec project-watch.yml
xcodebuild -project Whiteout.xcodeproj -scheme WhiteoutWatch -destination 'platform=watchOS Simulator,name=Apple Watch Series 12 (46mm)' build
```

`DEVELOPMENT_TEAM` is intentionally unset. Simulator builds do not need it. For a device build, set your own team in Xcode, and change the `com.example.whiteout` bundle identifier if you want.

## Built with

Whiteout was built with Grok Build, with a UI polish pass by GPT-6.3 Astra.

## Data

Trail and lift geometry comes from OpenSkiData (OpenStreetMap and Skimap.org contributors). Morning Check data comes from the National Weather Service, USDA NRCS SNOTEL, the Northwest Avalanche Center, and the Washington State Department of Transportation.

## License

MIT. See [LICENSE](LICENSE).

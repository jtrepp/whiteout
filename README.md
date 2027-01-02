# Whiteout

Whiteout is a native ski-day tracker for iPhone (iOS 17+) with an optional Apple Watch companion (watchOS 10+) and Lock Screen Live Activity. It splits a ski day into lifts, runs, and idle time, labels them against cached OpenStreetMap/OpenSkiMap trail maps for resorts worldwide, and shows vertical, distance, speed, live lift status, weather, and webcams. It works on an iPhone alone, so an Apple Watch is not required.

<p align="center">
  <img src="docs/screenshots/track.png" width="22%" alt="Track screen showing vertical, runs, current speed, and top speed">
  <img src="docs/screenshots/map.png" width="22%" alt="Resort trail and lift map">
  <img src="docs/screenshots/morning_check.png" width="22%" alt="Morning Check with weather, lift status, and webcams">
  <img src="docs/screenshots/day_summary.png" width="22%" alt="Day Summary with runs, vertical, distance, and a lift/run timeline">
</p>

## Repository

- Canonical repository: Cursor Origin, https://cursor.com/codebase/jt-repp/whiteout (clone: https://origin.cursor.com/jt-repp/whiteout.git).
- GitHub, https://github.com/jtrepp/whiteout, is a mirror kept for public visibility. Push changes to Origin, not to GitHub.

## Features

- **Multi-resort picker + GPS auto-detect.** Built-in catalog of 26 North American and international ski resorts with one-tap GPS auto-detection and on-device OpenStreetMap / OpenSkiMap GeoJSON caching via Overpass (plus bundled offline Stevens Pass map).
- **Overhauled Track screen + Lock Screen Live Activity.** Glove-friendly Start / Pause / Resume / End Day controls with haptics, a live Current Run / Current Lift card, a real-time Run & Lift Timeline, and an `ActivityKit` Live Activity for the Lock Screen and Dynamic Island.
- **Decluttered Map + Live Lift Status & Wait Times.** Zoom-aware label decluttering, quick-toggle layer chips (Lifts, Runs, Track, Labels), live open/closed/hold lift status via MtnPowder (with Liftie fallback), official resort wait times where published, and on-device observed queue wait-time estimation from your session laps.
- **Universal Morning Check + Resort Webcams.** Global Open-Meteo mountain weather for any latitude/longitude, US National Weather Service alpine grid forecasts, resort webcams keyed to the selected resort, and optional regional adapters (NWAC avalanche, USDA SNOTEL, and WSDOT pass/road cameras for WA/PNW resorts).
- **Optional Apple Watch companion.** Starts a downhill-skiing `HKWorkoutSession`, records heart rate, active energy, and snow-sports distance, and sends the workout to the iPhone with `WatchConnectivity`.
- **GPX import and export.** Replay a GPX file, including Slopes and Strava exports, or export a recorded day.
- **Opt-in workout sync.** Off by default. When enabled, Whiteout posts a Health Auto Export (HAE) JSON workout to a server you configure.

## Architecture

| Path | Role |
| --- | --- |
| `Sources/SkiTrackerKit` | Swift package with the state machine, track cleaner, map matcher, resort catalog, OSM/Overpass map cache, lift status service, GPX codec, Morning Check feeds, Live Activity attributes, and workout sync. |
| `App` | SwiftUI iPhone app (Track, Map, Morning Check, History, Resort Picker). |
| `Widgets` | WidgetKit / ActivityKit Lock Screen & Dynamic Island Live Activity extension. |
| `WatchApp` | SwiftUI watchOS companion. |
| `project.yml` | [XcodeGen](https://github.com/yonaskolb/XcodeGen) spec for the iPhone app, Live Activity widget extension, and Watch app. |
| `project-watch.yml` | Same project, with the Watch app embedded in the iPhone app. |

## Quick start

Requirements: macOS with Xcode 16 or later, and XcodeGen (`brew install xcodegen`).

```bash
swift test
xcodegen generate
xcodebuild -project Whiteout.xcodeproj -scheme Whiteout -destination 'platform=iOS Simulator,name=iPhone 17' build
xcodebuild -project Whiteout.xcodeproj -scheme WhiteoutWatch -destination 'platform=watchOS Simulator,name=Apple Watch Series 12 (46mm)' build
```

`DEVELOPMENT_TEAM` is intentionally unset. Simulator builds do not need it. For a device build, set your own team in Xcode (or pass `DEVELOPMENT_TEAM` and `PRODUCT_BUNDLE_IDENTIFIER` overrides to `xcodebuild`).

### Device builds without Live Activities

Generate a device project with the iPhone and Watch apps, omitting the WidgetKit
Live Activity extension when a signing account cannot provision that extension:

```bash
python3 scripts/generate_device_project.py --without-live-activities --team YOUR_TEAM_ID --bundle-id com.example.whiteout
xcodebuild -project Whiteout.xcodeproj -scheme Whiteout -destination 'generic/platform=iOS' -allowProvisioningUpdates build
```

The extension source stays in the repository. Omit --without-live-activities
to include it in the device project. The default xcodegen generate and
xcodegen generate --spec project-watch.yml commands continue to include the
extension, including for simulator builds.

## Data

Trail and lift geometry comes from OpenStreetMap / OpenSkiMap contributors. Weather comes from Open-Meteo and the US National Weather Service. Live lift status comes from MtnPowder and Liftie. Regional PNW adapters use USDA NRCS SNOTEL, the Northwest Avalanche Center, and WSDOT.

## License

MIT. See [LICENSE](LICENSE).

import SwiftUI

@main
struct WhiteoutApp: App {
    private enum Tab: String { case track, map, morning, history }

    @StateObject private var store: SkiAppStore
    @State private var selection: Tab

    init() {
        let arguments = ProcessInfo.processInfo.arguments
        let demo = arguments.contains("-demo-day")
        _store = StateObject(wrappedValue: SkiAppStore(isDemo: demo))
        var initialTab = Tab.track
        if demo, let index = arguments.firstIndex(of: "-demo-tab"),
           let value = arguments.dropFirst(index + 1).first {
            initialTab = Tab(rawValue: value) ?? .track
        }
        _selection = State(initialValue: initialTab)
    }

    var body: some Scene {
        WindowGroup {
            TabView(selection: $selection) {
                TrackView()
                    .tabItem { Label("Track", systemImage: "figure.skiing.downhill") }
                    .tag(Tab.track)
                ResortMapView()
                    .tabItem { Label("Map", systemImage: "map") }
                    .tag(Tab.map)
                MorningCheckView()
                    .tabItem { Label("Morning", systemImage: "snowflake") }
                    .tag(Tab.morning)
                HistorySettingsView()
                    .tabItem { Label("History", systemImage: "clock.arrow.circlepath") }
                    .tag(Tab.history)
            }
            .tint(Alpine.accent)
            .environmentObject(store)
        }
    }
}

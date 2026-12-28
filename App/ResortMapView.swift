import MapKit
import SkiTrackerKit
import SwiftUI

struct ResortMapView: View {
    @EnvironmentObject var store: SkiAppStore
    @State private var showRuns = true
    @State private var showLifts = true
    @State private var showTrack = true
    @State private var position: MapCameraPosition = .automatic

    var body: some View {
        Map(position: $position, interactionModes: [.pan, .zoom]) {
            if let map = store.resortMap {
                if showRuns { trails(map.runs) }
                if showLifts { trails(map.lifts) }
            }
            if showTrack {
                ForEach(store.mapSegments) { segment in
                    recording(segment.coordinates, kind: segment.kind)
                }
                recording(store.liveTrack, kind: store.liveState)
                if let point = store.liveTrack.last {
                    Annotation(store.currentOrLastLabel, coordinate: point.location) {
                        Circle().fill(store.liveState.color).frame(width: 15, height: 15)
                            .overlay(Circle().stroke(.white, lineWidth: 3)).shadow(radius: 3)
                    }
                    .annotationTitles(.hidden)
                }
            }
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
        .mapControls { }
        .ignoresSafeArea(edges: .top)
        .overlay(alignment: .top) {
            HStack {
                Label("Stevens Pass", systemImage: "mountain.2.fill")
                    .font(.headline).padding(.horizontal, 16).frame(height: 46)
                    .background(.regularMaterial, in: Capsule())
                Spacer()
                Button {
                    withAnimation { position = .automatic }
                } label: {
                    Image(systemName: "viewfinder").frame(width: 46, height: 46)
                }
                .accessibilityLabel("Fit trails to map")
                .background(.regularMaterial, in: Circle())
                Menu {
                    Toggle("Trails", isOn: $showRuns)
                    Toggle("Lifts", isOn: $showLifts)
                    Toggle("Recorded track", isOn: $showTrack)
                } label: {
                    Image(systemName: "square.3.layers.3d").frame(width: 46, height: 46)
                }
                .accessibilityLabel("Map layers")
                .background(.regularMaterial, in: Circle())
            }
            .font(.title3.bold()).foregroundStyle(.primary)
            .padding(.horizontal).padding(.top, 8)
        }
        .overlay(alignment: .bottom) {
            if showRuns || showLifts || hasRecording {
                legend.padding(.bottom, 34)
            }
        }
        .fontDesign(.rounded)
    }

    private var hasRecording: Bool {
        showTrack && (store.isTracking || store.selectedSession != nil)
    }

    @MapContentBuilder
    private func trails(_ features: [SkiFeature]) -> some MapContent {
        ForEach(features) { feature in
            ForEach(Array(feature.polylines.enumerated()), id: \.offset) { _, line in
                let points = line.map(\.location)
                let lift = feature.kind == .lift
                let dash: [CGFloat] = lift ? [7, 5] : (feature.difficulty == .expert ? [2, 3] : [])
                MapPolyline(coordinates: points)
                    .stroke(.white.opacity(0.85), lineWidth: 4.2)
                MapPolyline(coordinates: points)
                    .stroke(lift ? Alpine.lift : feature.difficulty.trailColor,
                            style: StrokeStyle(lineWidth: lift ? 2 : 2.5, lineJoin: .round, dash: dash))
            }
        }
    }

    @MapContentBuilder
    private func recording(_ path: [SkiCoordinate], kind: SkiActivityState) -> some MapContent {
        if path.count > 1 && kind != .idle {
            let points = path.map(\.location)
            MapPolyline(coordinates: points)
                .stroke(.white, style: StrokeStyle(lineWidth: 7.5, lineCap: .round, lineJoin: .round))
            MapPolyline(coordinates: points)
                .stroke(kind.color, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
        }
    }

    private var legend: some View {
        VStack(spacing: 9) {
            if hasRecording {
                let count = store.isTracking ? store.liveRunCount : store.selectedSession?.runCount ?? 0
                let feet = store.isTracking ? store.liveVerticalFeet : store.selectedSession?.totalVerticalFeet ?? 0
                let lifts = store.mapSegments.filter { $0.kind == .lift }.count + (store.liveState == .lift ? 1 : 0)
                HStack(spacing: 14) {
                    Label(count == 1 ? "1 run" : "\(count) runs", systemImage: "figure.skiing.downhill")
                        .foregroundStyle(Alpine.accent)
                    Text("\(Alpine.number(feet)) ft")
                    Label(lifts == 1 ? "1 lift" : "\(lifts) lifts", systemImage: "cablecar.fill")
                        .foregroundStyle(Alpine.lift).padding(.horizontal, 8).padding(.vertical, 3)
                        .background(.white.opacity(0.95), in: Capsule())
                }
                .font(.subheadline.bold()).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.75)
            }
            if showRuns || showLifts {
                HStack(spacing: 10) {
                    if showRuns {
                        key(.easy, "Green")
                        key(.intermediate, "Blue")
                        key(.advanced, "Black")
                        key(.expert, "Double")
                    }
                    if showLifts {
                        HStack(spacing: 3) {
                            Text("╌").font(.headline)
                            Text("Lift")
                        }
                    }
                }
                .font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.75)
            }
        }
        .padding(.vertical, 12).padding(.horizontal, 18)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24))
        .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
        .padding(.horizontal)
    }

    private func key(_ difficulty: SkiDifficulty, _ title: String) -> some View {
        HStack(spacing: 4) {
            DifficultyMark(difficulty: difficulty)
            Text(title)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(difficulty.displayLabel)
    }
}

private extension SkiCoordinate {
    var location: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }
}

private extension SkiDifficulty {
    var trailColor: Color {
        switch self {
        case .novice, .easy: Color(red: 0.02, green: 0.57, blue: 0.31)
        case .intermediate: Color(red: 0.03, green: 0.39, blue: 0.89)
        case .advanced, .expert: .black
        case .freeride: .purple
        default: .gray
        }
    }
}

struct DifficultyMark: View {
    let difficulty: SkiDifficulty

    var body: some View {
        HStack(spacing: -2) {
            switch difficulty {
            case .novice, .easy: Image(systemName: "circle.fill")
            case .intermediate: Image(systemName: "square.fill")
            default:
                Image(systemName: "diamond.fill")
                if difficulty == .expert { Image(systemName: "diamond.fill") }
            }
        }
        .font(.system(size: 11)).foregroundStyle(difficulty.trailColor)
        .background(.white, in: RoundedRectangle(cornerRadius: 3))
        .accessibilityLabel(difficulty.displayLabel)
    }
}

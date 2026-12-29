import MapKit
import SkiTrackerKit
import SwiftUI

struct ResortMapView: View {
    @EnvironmentObject var store: SkiAppStore
    @State private var showRuns = true
    @State private var showLifts = true
    @State private var showTrack = true
    @State private var showLabels = true
    @State private var showingResortPicker = false
    @State private var showingLiftSheet = false
    @State private var cameraLatDelta: Double = 0.045
    @State private var position: MapCameraPosition = .automatic

    private var liftLabelFeatures: [SkiFeature] {
        guard showLabels, showLifts, cameraLatDelta <= 0.042, let map = store.resortMap else { return [] }
        let minSpacingMeters = max(140.0, cameraLatDelta * 8_500.0)
        return declutter(map.lifts, minSpacingMeters: minSpacingMeters, limit: 16)
    }

    private var runLabelFeatures: [SkiFeature] {
        guard showLabels, showRuns, cameraLatDelta <= 0.018, let map = store.resortMap else { return [] }
        let minSpacingMeters = max(95.0, cameraLatDelta * 9_000.0)
        return declutter(map.runs, minSpacingMeters: minSpacingMeters, limit: 20)
    }

    var body: some View {
        Map(position: $position, interactionModes: [.pan, .zoom]) {
            if let map = store.resortMap {
                if showRuns { trails(map.runs) }
                if showLifts { trails(map.lifts) }

                ForEach(liftLabelFeatures) { lift in
                    if let mid = lift.midpoint {
                        let status = LiftStatusService.match(featureName: lift.name, in: store.liftStatuses)
                        Annotation(lift.name, coordinate: mid.location) {
                            LiftMapPill(name: lift.name, status: status)
                        }
                        .annotationTitles(.hidden)
                    }
                }

                ForEach(runLabelFeatures) { run in
                    if let mid = run.midpoint {
                        Annotation(run.name, coordinate: mid.location) {
                            RunMapPill(name: run.name, difficulty: run.difficulty)
                        }
                        .annotationTitles(.hidden)
                    }
                }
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
        .onMapCameraChange(frequency: .onEnd) { context in
            cameraLatDelta = context.region.span.latitudeDelta
        }
        .onAppear {
            centerOnResort(store.selectedResort)
        }
        .onChange(of: store.selectedResort.id) { _, _ in
            centerOnResort(store.selectedResort)
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
        .mapControls { }
        .ignoresSafeArea(edges: .top)
        .overlay(alignment: .top) {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Button {
                        showingResortPicker = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "mountain.2.fill")
                                .foregroundStyle(Alpine.accent)
                            Text(store.selectedResort.name)
                                .font(.headline)
                                .lineLimit(1)
                            Image(systemName: "chevron.down")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 44)
                        .background(.regularMaterial, in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Button {
                        showingLiftSheet = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "cablecar.fill")
                            if let snap = store.liftStatuses, !snap.lifts.isEmpty {
                                Text("\(snap.openCount)/\(snap.lifts.count)")
                                    .font(.caption.bold())
                                    .monospacedDigit()
                            }
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 44)
                        .background(.regularMaterial, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Live lift status")

                    Button {
                        withAnimation { centerOnResort(store.selectedResort) }
                    } label: {
                        Image(systemName: "viewfinder").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Fit resort to map")
                    .background(.regularMaterial, in: Circle())
                }
                .font(.subheadline.bold())
                .foregroundStyle(.primary)

                // Quick-toggle layer strip
                HStack(spacing: 8) {
                    layerChip("Lifts", icon: "cablecar.fill", isOn: $showLifts)
                    layerChip("Runs", icon: "figure.skiing.downhill", isOn: $showRuns)
                    layerChip("Track", icon: "point.topleft.down.curvedto.point.bottomright.up", isOn: $showTrack)
                    layerChip("Labels", icon: "tag.fill", isOn: $showLabels)
                    Spacer()
                }
            }
            .padding(.horizontal)
            .padding(.top, 8)
        }
        .overlay(alignment: .bottom) {
            VStack(spacing: 6) {
                if store.isLoadingMap {
                    Label("Loading OpenSkiMap trails…", systemImage: "arrow.down.circle")
                        .font(.caption.bold())
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.regularMaterial, in: Capsule())
                }
                if showRuns || showLifts || hasRecording {
                    legend
                }
            }
            .padding(.bottom, 24)
        }
        .fontDesign(.rounded)
        .sheet(isPresented: $showingResortPicker) {
            ResortPickerSheet()
        }
        .sheet(isPresented: $showingLiftSheet) {
            LiftStatusSheet()
        }
    }

    private func centerOnResort(_ resort: SkiResort) {
        if resort.bbox.count == 4 {
            let center = CLLocationCoordinate2D(
                latitude: (resort.bbox[1] + resort.bbox[3]) * 0.5,
                longitude: (resort.bbox[0] + resort.bbox[2]) * 0.5
            )
            let span = MKCoordinateSpan(
                latitudeDelta: max(0.018, (resort.bbox[3] - resort.bbox[1]) * 0.95),
                longitudeDelta: max(0.018, (resort.bbox[2] - resort.bbox[0]) * 0.95)
            )
            cameraLatDelta = span.latitudeDelta
            position = .region(MKCoordinateRegion(center: center, span: span))
        } else {
            position = .automatic
        }
    }

    private func declutter(_ features: [SkiFeature], minSpacingMeters: Double, limit: Int) -> [SkiFeature] {
        var kept: [SkiFeature] = []
        var keptCoords: [SkiCoordinate] = []
        var seenNames = Set<String>()

        for feature in features {
            guard kept.count < limit else { break }
            guard !feature.name.isEmpty, !feature.name.hasPrefix("Unnamed") else { continue }
            guard !seenNames.contains(feature.name) else { continue }
            guard let mid = feature.midpoint else { continue }

            let tooClose = keptCoords.contains {
                SkiMapMatcher.distanceMeters($0, mid) < minSpacingMeters
            }
            if !tooClose {
                kept.append(feature)
                keptCoords.append(mid)
                seenNames.insert(feature.name)
            }
        }
        return kept
    }

    private func layerChip(_ title: String, icon: String, isOn: Binding<Bool>) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.15)) {
                isOn.wrappedValue.toggle()
            }
        } label: {
            Label(title, systemImage: icon)
                .font(.caption.bold())
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(isOn.wrappedValue ? AnyShapeStyle(Alpine.lift) : AnyShapeStyle(.regularMaterial), in: Capsule())
                .foregroundStyle(isOn.wrappedValue ? .white : .primary)
        }
        .buttonStyle(.plain)
    }

    private var hasRecording: Bool {
        showTrack && (store.isTracking || store.selectedSession != nil)
    }

    @MapContentBuilder
    private func trails(_ features: [SkiFeature]) -> some MapContent {
        ForEach(features) { feature in
            let liftStatus = feature.kind == .lift
                ? LiftStatusService.match(featureName: feature.name, in: store.liftStatuses)?.status
                : nil
            ForEach(Array(feature.polylines.enumerated()), id: \.offset) { _, line in
                let points = line.map(\.location)
                let lift = feature.kind == .lift
                let dash: [CGFloat] = lift ? [7, 5] : (feature.difficulty == .expert ? [2, 3] : [])
                let strokeColor: Color = {
                    if lift {
                        switch liftStatus {
                        case .open: return .green
                        case .hold: return .orange
                        case .closed: return .red
                        default: return Alpine.lift
                        }
                    }
                    return feature.difficulty.trailColor
                }()
                MapPolyline(coordinates: points)
                    .stroke(.white.opacity(0.85), lineWidth: 4.2)
                MapPolyline(coordinates: points)
                    .stroke(strokeColor,
                            style: StrokeStyle(lineWidth: lift ? 2.4 : 2.5, lineJoin: .round, dash: dash))
            }
        }
    }

    @MapContentBuilder
    private func recording(_ path: [SkiCoordinate], kind: SkiActivityState) -> some MapContent {
        if path.count > 1 && kind != .idle {
            let points = path.map(\.location)
            MapPolyline(coordinates: points).stroke(.white, lineWidth: 7)
            MapPolyline(coordinates: points).stroke(kind.color, style: StrokeStyle(lineWidth: 4.2, lineCap: .round, lineJoin: .round))
        }
    }

    private var legend: some View {
        HStack(spacing: 12) {
            if showRuns {
                legendDot(.green, "Green")
                legendDot(.blue, "Blue")
                legendDot(.primary, "Black")
            }
            if showLifts {
                legendDot(Alpine.lift, "Lifts")
            }
            if hasRecording {
                legendDot(Alpine.run, "Track")
            }
        }
        .font(.caption.weight(.medium))
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
    }

    private func legendDot(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label)
        }
    }
}

private struct LiftMapPill: View {
    let name: String
    let status: LiftStatusInfo?

    private var dotColor: Color {
        switch status?.status {
        case .open: return .green
        case .hold: return .orange
        case .closed: return .red
        case .scheduled: return .blue
        default: return Alpine.lift
        }
    }

    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(dotColor).frame(width: 7, height: 7)
            Text(name)
                .font(.caption2.bold())
                .lineLimit(1)
            if let wait = status?.waitMinutes {
                Text("\(wait)m")
                    .font(.caption2.bold())
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(.ultraThickMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.14), radius: 3, y: 1)
    }
}

private struct RunMapPill: View {
    let name: String
    let difficulty: SkiDifficulty

    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(difficulty.trailColor).frame(width: 6, height: 6)
            Text(name)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(.regularMaterial, in: Capsule())
    }
}

struct LiftStatusSheet: View {
    @EnvironmentObject var store: SkiAppStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let snap = store.liftStatuses, !snap.lifts.isEmpty {
                    Section {
                        HStack {
                            statusCount("Open", count: snap.openCount, color: .green)
                            Spacer()
                            statusCount("Hold", count: snap.holdCount, color: .orange)
                            Spacer()
                            statusCount("Closed", count: snap.closedCount, color: .red)
                            if snap.scheduledCount > 0 {
                                Spacer()
                                statusCount("Sched", count: snap.scheduledCount, color: .blue)
                            }
                        }
                        .padding(.vertical, 4)
                    } header: {
                        Text("\(store.selectedResort.name) · \(snap.source)")
                    }

                    Section("Lifts & Wait Times") {
                        ForEach(snap.lifts) { lift in
                            HStack(spacing: 10) {
                                Circle().fill(color(for: lift.status)).frame(width: 10, height: 10)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(lift.name).font(.subheadline.bold())
                                    if let type = lift.liftType, !type.isEmpty {
                                        Text(type).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                if let wait = lift.waitMinutes {
                                    Text(lift.waitSource == .observedSession ? "~\(wait)m est" : "\(wait) min")
                                        .font(.caption.bold())
                                        .monospacedDigit()
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(.blue.opacity(0.14), in: Capsule())
                                }
                                Text(lift.status.displayLabel)
                                    .font(.caption.bold())
                                    .foregroundStyle(color(for: lift.status))
                            }
                        }
                    }
                } else {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Live lift feed unavailable for \(store.selectedResort.name)")
                                .font(.headline)
                            Text("Resorts backed by MtnPowder (e.g. Crystal Mountain, Mammoth, Palisades, Winter Park, Steamboat, Solitude, Sugarbush, Stratton, Tremblant) report live open/closed/hold status and official wait times. Observed queue times also populate automatically from your recorded laps.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 6)
                    }
                }
            }
            .navigationTitle("Lift Status")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        Task { await store.refreshLiftStatuses() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .fontDesign(.rounded)
    }

    private func statusCount(_ label: String, count: Int, color: Color) -> some View {
        VStack(spacing: 2) {
            Text("\(count)").font(.title2.bold()).monospacedDigit().foregroundStyle(color)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func color(for status: LiftOperationalStatus) -> Color {
        switch status {
        case .open: return .green
        case .hold: return .orange
        case .closed: return .red
        case .scheduled: return .blue
        case .unknown: return Alpine.idle
        }
    }
}

private extension SkiCoordinate {
    var location: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}



import SkiTrackerKit
import SwiftUI
import UniformTypeIdentifiers

struct HistorySettingsView: View {
    @EnvironmentObject var store: SkiAppStore
    @State private var showingSettings = false
    @State private var showingDays = false

    var body: some View {
        NavigationStack {
            Group {
                if let session = store.selectedSession {
                    DaySummary(session: session).id(session.id)
                } else {
                    ContentUnavailableView {
                        Label("No ski days yet", systemImage: "mountain.2")
                    } description: {
                        Text("Start a day on Track or import a Slopes GPX in Settings.")
                    } actions: {
                        Button("Open Settings") { showingSettings = true }.buttonStyle(.borderedProminent)
                    }
                }
            }
            .background(Alpine.background.ignoresSafeArea())
            .navigationTitle(store.sessions.isEmpty ? "History" : "Day Summary")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !store.sessions.isEmpty {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Ski days", systemImage: "calendar") { showingDays = true }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "gearshape") { showingSettings = true }
                }
            }
            .sheet(isPresented: $showingSettings) { SkiSettings() }
            .sheet(isPresented: $showingDays) { days }
        }
        .fontDesign(.rounded)
    }

    private var days: some View {
        NavigationStack {
            List(store.sessions) { session in
                Button {
                    store.selectedSessionID = session.id
                    showingDays = false
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(session.resortName).font(.headline)
                            Spacer()
                            Text(session.startedAt, style: .date)
                        }
                        Text("\(session.runCount) runs · \(Alpine.number(session.totalVerticalFeet)) ft · \(Alpine.duration(session.duration))")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
            }
            .navigationTitle("Ski Days")
            .toolbar { Button("Done") { showingDays = false } }
        }
    }
}

private struct SkiSettings: View {
    @EnvironmentObject var store: SkiAppStore
    @Environment(\.dismiss) private var dismiss
    @State private var showingImporter = false
    @State private var feedback: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Sync workouts to your server", isOn: $store.miniHealthSyncEnabled)
                    if store.miniHealthSyncEnabled, let latest = store.sessions.first {
                        Button("Sync Latest Day Now") {
                            Task {
                                await store.syncToMini(latest)
                                feedback = store.statusMessage
                            }
                        }
                    }
                } footer: {
                    Text("Off by default. Turn on only to send ski days to your own workout server.")
                }
                Button("Import / Replay Slopes GPX", systemImage: "square.and.arrow.down") {
                    showingImporter = true
                }
                if store.isDemo { Text("Import and sync are off in demo mode.") }
                if let feedback { Text(feedback).font(.footnote) }
            }
            .disabled(store.isDemo)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.xml, .skiGPX]) { result in
                do {
                    let previousCount = store.sessions.count
                    store.importAndReplayGPX(from: try result.get())
                    if store.sessions.count > previousCount { dismiss() }
                    else { feedback = store.statusMessage }
                } catch {
                    feedback = error.localizedDescription
                }
            }
        }
    }
}

private extension UTType {
    static let skiGPX = UTType(filenameExtension: "gpx") ?? .xml
}

private struct GPXExport: Transferable {
    let day: SkiSessionSummary

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .skiGPX) { export in
            Data(GPXCodec.exportGPX(session: export.day).utf8)
        }
        .suggestedFileName("Whiteout.gpx")
    }
}

private struct DaySummary: View {
    let session: SkiSessionSummary

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text(session.resortName).font(.title3.bold())
                        Spacer()
                        Text(session.startedAt, format: .dateTime.month().day().year())
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Alpine.ice)
                    }
                    Divider().overlay(.white.opacity(0.24))
                    HStack {
                        AlpineMetric(title: "Runs", value: session.runCount.formatted(), size: 40)
                        AlpineMetric(title: "Vertical", value: Alpine.number(session.totalVerticalFeet), unit: "ft", size: 40)
                    }
                    HStack {
                        AlpineMetric(title: "Distance", value: Alpine.number(session.totalDownhillDistanceMiles, digits: 2), unit: "mi")
                        AlpineMetric(title: "Total Time", value: Alpine.duration(session.duration))
                    }
                }
                .alpineHero()
                highlights
                ActivityBreakdown(session: session)
                HStack {
                    Text("Run by run").font(.title3.bold())
                    Spacer()
                    if !store.isDemo {
                        ShareLink(item: GPXExport(day: session), preview: SharePreview("Whiteout.gpx")) {
                            Label("Export GPX", systemImage: "square.and.arrow.up").font(.subheadline.bold())
                        }
                        .frame(minHeight: 44)
                    }
                }
                .padding(.top, 6)
                ForEach(Array(session.segments.enumerated()), id: \.element.id) { index, segment in
                    if segment.kind != .idle {
                        SegmentRow(segment: segment, number: session.segments.prefix(through: index).filter { $0.kind == segment.kind }.count)
                    }
                }
            }
            .padding()
        }
    }

    @EnvironmentObject private var store: SkiAppStore

    private var highlights: some View {
        let runs = session.runs
        let peak = session.samples.lazy.map { ($0.repairedAltitudeMeters ?? $0.altitudeMeters) * 3.28084 }.max()
        return LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            AlpineMetric(title: "Top Speed", value: Alpine.number(session.maxSpeedMPH, digits: 1), unit: "mph", icon: "bolt.fill")
                .alpineCard(padding: 14)
            AlpineMetric(title: "Tallest Run", value: Alpine.number(runs.map(\.verticalFeet).max() ?? 0), unit: "ft", icon: "arrow.down.right")
                .alpineCard(padding: 14)
            AlpineMetric(title: "Peak Alt", value: peak.map { Alpine.number($0) } ?? "—", unit: "ft", icon: "mountain.2.fill")
                .alpineCard(padding: 14)
            AlpineMetric(title: "Longest Run", value: Alpine.number(runs.map(\.distanceMiles).max() ?? 0, digits: 2), unit: "mi", icon: "point.topleft.down.to.point.bottomright.curvepath")
                .alpineCard(padding: 14)
        }
    }
}

private struct ActivityBreakdown: View {
    private struct Interval {
        let kind: SkiActivityState
        let offset: TimeInterval
        let length: TimeInterval
    }
    let session: SkiSessionSummary
    private let intervals: [Interval]

    init(session: SkiSessionSummary) {
        self.session = session
        // Tracking backfills the start of a segment. Count overlaps only once and fill gaps with idle time.
        var cursor = session.startedAt
        var spans: [Interval] = []
        func append(_ kind: SkiActivityState, until date: Date) {
            let end = min(date, session.endedAt)
            guard end > cursor else { return }
            spans.append(Interval(kind: kind, offset: cursor.timeIntervalSince(session.startedAt),
                                  length: end.timeIntervalSince(cursor)))
            cursor = end
        }
        for segment in session.segments {
            append(.idle, until: segment.startDate)
            append(segment.kind, until: segment.endDate)
        }
        append(.idle, until: session.endedAt)
        intervals = spans
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                ring(.run, "Skiing")
                ring(.lift, "Lift")
                ring(.idle, "Idle")
            }
            Canvas { context, size in
                let scale = size.width / max(1, session.duration)
                for interval in intervals {
                    let rect = CGRect(x: interval.offset * scale, y: 0, width: interval.length * scale, height: size.height)
                    context.fill(Path(rect), with: .color(interval.kind.color))
                }
            }
            .frame(height: 14).clipShape(Capsule())
            HStack {
                Text(session.startedAt, style: .time)
                Spacer()
                Text(session.endedAt, style: .time)
            }
            .font(.caption.weight(.medium)).foregroundStyle(.secondary)
        }
        .alpineCard()
    }

    private func ring(_ kind: SkiActivityState, _ title: String) -> some View {
        let time = intervals.filter { $0.kind == kind }.reduce(0) { $0 + $1.length }
        return VStack(spacing: 5) {
            ZStack {
                Circle().stroke(kind.color.opacity(0.18), lineWidth: 5)
                Circle().trim(from: 0, to: time / max(1, session.duration))
                    .stroke(kind.color, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: kind.icon).font(.headline)
            }
            .frame(width: 46, height: 46).padding(.bottom, 4)
            Text(title).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            Text(Alpine.duration(time)).font(.headline).monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

private struct SegmentRow: View {
    let segment: SkiSegment
    let number: Int

    var body: some View {
        DisclosureGroup {
            Divider().padding(.vertical, 6)
            LabeledContent("Time", value: "\(segment.startDate.formatted(date: .omitted, time: .shortened)) – \(segment.endDate.formatted(date: .omitted, time: .shortened))")
            LabeledContent("Duration", value: Alpine.duration(segment.duration))
            LabeledContent("Distance", value: "\(Alpine.number(segment.distanceMiles, digits: 2)) mi")
        } label: {
            HStack(spacing: 12) {
                Image(systemName: segment.kind.icon).font(.headline)
                    .foregroundStyle(.white).frame(width: 38, height: 38)
                    .background(segment.kind.color, in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 5) {
                        Text("\(number). \(segment.matchedName ?? segment.kind.displayName)").font(.headline)
                        if let difficulty = segment.matchedDifficulty, segment.kind == .run, difficulty != .unknown {
                            DifficultyMark(difficulty: difficulty)
                        }
                    }
                    Text("\(Alpine.number(segment.verticalFeet)) ft · \(Alpine.number(segment.maxSpeedMPH, digits: 1)) mph max")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .font(.subheadline).monospacedDigit().alpineCard(padding: 14)
    }
}

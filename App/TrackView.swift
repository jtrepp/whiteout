import SkiTrackerKit
import SwiftUI
import UIKit

struct TrackView: View {
    @EnvironmentObject var store: SkiAppStore
    @State private var confirmingEnd = false
    @State private var showingResortPicker = false

    private var elapsedSeconds: TimeInterval {
        guard store.isTracking, let started = store.sessionStartedAt else {
            return store.selectedSession?.duration ?? 0
        }
        return max(0, Date().timeIntervalSince(started))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                resortTopBar
                heroDayCard
                if store.isTracking {
                    currentActivityCard
                }
                speedRow
                if let message = store.statusMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                }
                timelineSection
            }
            .padding()
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            gloveControls
        }
        .background(Alpine.background.ignoresSafeArea())
        .fontDesign(.rounded)
        .sheet(isPresented: $showingResortPicker) {
            ResortPickerSheet()
        }
    }

    // MARK: - Top Resort Selector Bar

    private var resortTopBar: some View {
        HStack(spacing: 10) {
            Button {
                showingResortPicker = true
            } label: {
                HStack(spacing: 8) {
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

            if let lifts = store.liftStatuses, !lifts.lifts.isEmpty {
                HStack(spacing: 5) {
                    Circle().fill(.green).frame(width: 8, height: 8)
                    Text("\(lifts.openCount)/\(lifts.lifts.count) lifts")
                        .font(.caption.bold())
                        .monospacedDigit()
                }
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(.regularMaterial, in: Capsule())
            }

            Button {
                store.autoDetectNearestResort()
            } label: {
                Group {
                    if store.isDetectingResort {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "location.fill")
                    }
                }
                .frame(width: 44, height: 44)
                .background(.regularMaterial, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Auto-detect nearest resort")
        }
    }

    // MARK: - Hero Day Summary Card

    private var heroDayCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: store.isPaused ? "pause.fill" : store.liveState.icon)
                        .font(.subheadline.bold())
                    Text(store.isPaused ? "Paused" : (store.isTracking ? store.liveState.title : "Ready"))
                        .font(.subheadline.bold())
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(store.isPaused ? Color.orange : store.liveState.color, in: Capsule())

                Spacer()

                if store.watchConnected, let hr = store.watchHeartRate {
                    Label("\(Int(hr)) bpm", systemImage: "heart.fill")
                        .font(.caption.bold())
                        .monospacedDigit()
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.white.opacity(0.16), in: Capsule())
                } else {
                    Text(store.selectedResort.region)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.white.opacity(0.75))
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Alpine.number(store.liveVerticalFeet))
                    .font(.system(size: 56, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                Text("ft vertical")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(.white.opacity(0.8))
            }

            HStack(spacing: 0) {
                heroStat(title: "Runs", value: "\(store.liveRunCount)")
                Spacer()
                heroStat(title: "Top Speed", value: "\(Alpine.number(store.liveMaxSpeedMPH, digits: 1)) mph")
                Spacer()
                heroStat(title: "Elapsed", value: Alpine.duration(elapsedSeconds))
            }
        }
        .alpineHero()
    }

    private func heroStat(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.72))
            Text(value)
                .font(.headline.bold())
                .monospacedDigit()
        }
    }

    // MARK: - Live Current-Run / Current-Lift Card

    private var currentActivityCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(
                    store.liveState == .lift ? "Current Lift" : (store.liveState == .run ? "Current Run" : "Current Status"),
                    systemImage: store.liveState.icon
                )
                .font(.caption.bold())
                .foregroundStyle(store.liveState.color)
                .textCase(.uppercase)

                Spacer()

                if let started = store.currentSegmentStartedAt {
                    Text(Alpine.duration(max(0, Date().timeIntervalSince(started))))
                        .font(.caption.bold())
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 10) {
                Text(store.currentOrLastLabel)
                    .font(.title2.bold())
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                if store.liveState == .run, let diff = store.currentSegmentDifficulty, diff != .unknown {
                    DifficultyMark(difficulty: diff)
                }

                Spacer()

                if let liftInfo = store.currentLiftStatus {
                    liftStatusPill(liftInfo)
                }
            }

            Divider()

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.liveState == .lift ? "Climb" : "Run Drop")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("\(Alpine.number(store.currentSegmentVerticalFeet)) ft")
                        .font(.title3.bold())
                        .monospacedDigit()
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Live Speed")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("\(Alpine.number(store.liveSpeedMPH, digits: 1)) mph")
                        .font(.title3.bold())
                        .monospacedDigit()
                }
            }
        }
        .alpineCard(padding: 18)
    }

    private func liftStatusPill(_ info: LiftStatusInfo) -> some View {
        let color: Color = switch info.status {
        case .open: .green
        case .hold: .orange
        case .closed: .red
        case .scheduled: .blue
        case .unknown: Alpine.idle
        }
        return HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            if let wait = info.waitMinutes {
                Text("\(info.status.displayLabel) · \(wait)m")
            } else {
                Text(info.status.displayLabel)
            }
        }
        .font(.caption.bold())
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(color.opacity(0.14), in: Capsule())
    }

    // MARK: - Speed Row

    private var speedRow: some View {
        HStack(spacing: 18) {
            AlpineMetric(
                title: "Current",
                value: Alpine.number(store.liveSpeedMPH, digits: 1),
                unit: "mph",
                icon: "speedometer",
                size: 36
            )
            Divider()
            AlpineMetric(
                title: "Top Speed",
                value: Alpine.number(store.liveMaxSpeedMPH, digits: 1),
                unit: "mph",
                icon: "bolt.fill",
                size: 36
            )
        }
        .alpineCard(padding: 18)
    }

    // MARK: - Run / Lift Timeline

    private var timelineSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Run & Lift Timeline", systemImage: "list.bullet.below.rectangle")
                    .font(.headline)
                Spacer()
                if !store.timelineSegments.isEmpty {
                    Text("\(store.timelineSegments.count) segments")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            .padding(.horizontal, 4)

            if store.timelineSegments.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("No runs recorded yet")
                        .font(.subheadline.bold())
                    Text("Tap Start Ski Day — runs and lifts will appear here automatically as you ski.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .alpineCard(padding: 16)
            } else {
                let total = store.timelineSegments.count
                ForEach(Array(store.timelineSegments.prefix(12).enumerated()), id: \.element.id) { idx, segment in
                    TrackTimelineRow(segment: segment, number: total - idx)
                }
            }
        }
    }

    // MARK: - Glove-Friendly Controls

    private var gloveControls: some View {
        HStack(spacing: 12) {
            if store.isTracking {
                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    store.togglePause()
                } label: {
                    Label(store.isPaused ? "Resume" : "Pause", systemImage: store.isPaused ? "play.fill" : "pause.fill")
                        .font(.title3.bold())
                        .frame(maxWidth: .infinity, minHeight: 62)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .tint(store.isPaused ? .green : .orange)

                Button {
                    UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
                    confirmingEnd = true
                } label: {
                    Label("End Day", systemImage: "stop.fill")
                        .font(.title3.bold())
                        .frame(maxWidth: .infinity, minHeight: 62)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .tint(Color(red: 0.80, green: 0.04, blue: 0.19))
            } else {
                Button {
                    UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
                    store.startSkiDay()
                } label: {
                    Label("Start Ski Day", systemImage: "figure.skiing.downhill")
                        .font(.title2.bold())
                        .frame(maxWidth: .infinity, minHeight: 64)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .tint(Alpine.lift)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
        .confirmationDialog("End this ski day?", isPresented: $confirmingEnd, titleVisibility: .visible) {
            Button("End & Save Day", role: .destructive) { store.stopSkiDay() }
            Button("Keep Tracking", role: .cancel) {}
        }
    }
}

private struct TrackTimelineRow: View {
    let segment: SkiSegment
    let number: Int

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: segment.kind.icon)
                .font(.subheadline.bold())
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(segment.kind.color, in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("\(number). \(segment.matchedName ?? segment.kind.displayName)")
                        .font(.subheadline.bold())
                        .lineLimit(1)
                    if segment.kind == .run, let diff = segment.matchedDifficulty, diff != .unknown {
                        DifficultyMark(difficulty: diff)
                    }
                }
                Text("\(segment.startDate.formatted(date: .omitted, time: .shortened)) · \(Alpine.duration(segment.duration))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text("\(Alpine.number(segment.verticalFeet)) ft")
                    .font(.subheadline.bold())
                    .monospacedDigit()
                if segment.kind == .run {
                    Text("\(Alpine.number(segment.maxSpeedMPH, digits: 1)) mph")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        }
        .alpineCard(padding: 12)
    }
}

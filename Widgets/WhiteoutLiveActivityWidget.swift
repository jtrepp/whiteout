import ActivityKit
import SkiTrackerKit
import SwiftUI
import WidgetKit

@main
struct WhiteoutWidgetBundle: WidgetBundle {
    var body: some Widget {
        WhiteoutLiveActivityWidget()
    }
}

struct WhiteoutLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WhiteoutActivityAttributes.self) { context in
            LockScreenLiveActivityView(context: context)
                .activityBackgroundTint(Color(red: 0.06, green: 0.13, blue: 0.25))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        Image(systemName: icon(for: context.state))
                            .foregroundStyle(color(for: context.state))
                        Text(context.attributes.resortName)
                            .font(.caption.bold())
                            .lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("\(context.state.runCount) runs")
                        .font(.caption.bold())
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(context.state.currentLabel)
                                .font(.headline)
                                .lineLimit(1)
                            Text(statusTitle(for: context.state))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        metricPill(value: "\(context.state.verticalFeet.formatted())", unit: "ft")
                        metricPill(value: String(format: "%.1f", context.state.currentSpeedMPH), unit: "mph")
                    }
                }
            } compactLeading: {
                Image(systemName: icon(for: context.state))
                    .foregroundStyle(color(for: context.state))
            } compactTrailing: {
                Text("\(context.state.verticalFeet.formatted()) ft")
                    .font(.caption2.bold())
                    .monospacedDigit()
            } minimal: {
                Image(systemName: icon(for: context.state))
                    .foregroundStyle(color(for: context.state))
            }
        }
    }

    private func metricPill(value: String, unit: String) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(value).font(.subheadline.bold()).monospacedDigit()
            Text(unit).font(.caption2).foregroundStyle(.secondary)
        }
    }

    private func icon(for state: WhiteoutActivityAttributes.ContentState) -> String {
        if state.isPaused { return "pause.fill" }
        switch state.stateRaw {
        case "run": return "figure.skiing.downhill"
        case "lift": return "cablecar.fill"
        default: return "snowflake"
        }
    }

    private func statusTitle(for state: WhiteoutActivityAttributes.ContentState) -> String {
        if state.isPaused { return "Paused" }
        switch state.stateRaw {
        case "run": return "Skiing"
        case "lift": return "On Lift"
        default: return "Idle"
        }
    }

    private func color(for state: WhiteoutActivityAttributes.ContentState) -> Color {
        if state.isPaused { return .orange }
        switch state.stateRaw {
        case "run": return Color(red: 0.95, green: 0.13, blue: 0.27)
        case "lift": return Color(red: 0.45, green: 0.65, blue: 0.98)
        default: return .gray
        }
    }
}

private struct LockScreenLiveActivityView: View {
    let context: ActivityViewContext<WhiteoutActivityAttributes>

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(context.attributes.resortName, systemImage: "mountain.2.fill")
                    .font(.caption.bold())
                    .foregroundStyle(.white.opacity(0.8))
                Spacer()
                Text(context.state.isPaused ? "PAUSED" : context.state.stateRaw.uppercased())
                    .font(.caption2.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(badgeColor, in: Capsule())
                    .foregroundStyle(.white)
            }

            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.state.currentLabel)
                        .font(.headline)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text("Top \(String(format: "%.1f", context.state.topSpeedMPH)) mph")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                        .monospacedDigit()
                }
                Spacer()
                HStack(spacing: 14) {
                    stat(value: context.state.verticalFeet.formatted(), unit: "ft")
                    stat(value: "\(context.state.runCount)", unit: "runs")
                    stat(value: String(format: "%.0f", context.state.currentSpeedMPH), unit: "mph")
                }
            }
        }
        .padding(16)
        .fontDesign(.rounded)
    }

    private var badgeColor: Color {
        if context.state.isPaused { return .orange }
        switch context.state.stateRaw {
        case "run": return Color(red: 0.95, green: 0.13, blue: 0.27)
        case "lift": return Color(red: 0.25, green: 0.42, blue: 0.72)
        default: return .gray
        }
    }

    private func stat(value: String, unit: String) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(value).font(.title3.bold()).foregroundStyle(.white).monospacedDigit()
            Text(unit).font(.caption2).foregroundStyle(.white.opacity(0.7))
        }
    }
}

import SwiftUI

struct WatchContentView: View {
    @StateObject private var manager = WatchSkiWorkoutManager()
    @State private var confirmingEnd = false
    @State private var changingWorkout = false

    private var state: (title: String, icon: String, color: Color) {
        switch manager.motionState {
        case "Skiing Run": ("Skiing", "figure.skiing.downhill", .red)
        case "Lift / Idle": ("Lift / Idle", "cablecar.fill", .indigo)
        default: (manager.motionState, manager.isActive ? "record.circle" : "mountain.2.fill", .gray)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                Label(state.title, systemImage: state.icon)
                    .font(.caption.bold()).padding(.horizontal, 10).padding(.vertical, 4)
                    .background(state.color.opacity(0.65), in: Capsule())
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(manager.verticalFeetDescended.formatted(.number.precision(.fractionLength(0))))
                        .font(.system(size: 43, weight: .bold, design: .rounded))
                    Text("ft").font(.headline).foregroundStyle(.secondary)
                }
                .lineLimit(1).minimumScaleFactor(0.55)
                .accessibilityElement(children: .combine).accessibilityLabel("Vertical feet: \(Int(manager.verticalFeetDescended))")
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(manager.runSegmentsDetected.formatted()).font(.title2.bold())
                    Text(manager.runSegmentsDetected == 1 ? "run" : "runs").font(.caption)
                    Spacer()
                    if manager.isActive, let rate = manager.heartRate {
                        Image(systemName: "heart.fill").foregroundStyle(.red).font(.caption)
                        Text(Int(rate).formatted()).font(.title3.bold())
                            .accessibilityLabel("\(Int(rate)) beats per minute")
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.75)
                Button {
                    if manager.isActive { confirmingEnd = true } else { changeWorkout(start: true) }
                } label: {
                    Label(manager.isActive ? "End Day" : "Start Day",
                          systemImage: manager.isActive ? "stop.fill" : "play.fill")
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.borderedProminent)
                .tint(manager.isActive ? .red : .indigo)
                .disabled(changingWorkout)
                .confirmationDialog("End this ski day?", isPresented: $confirmingEnd, titleVisibility: .visible) {
                    Button("End Day", role: .destructive) { changeWorkout(start: false) }
                    Button("Keep Tracking", role: .cancel) {}
                }
                if let note = manager.statusNote, note != "Running (iPhone handles GPS)", note != "Synced to iPhone" {
                    Text(note).font(.caption2).foregroundStyle(.secondary)
                }
            }
            .monospacedDigit().fontDesign(.rounded)
            .padding(.horizontal, 4)
        }
    }

    private func changeWorkout(start: Bool) {
        changingWorkout = true
        Task {
            defer { changingWorkout = false }
            if start { await manager.startSkiWorkout() } else { await manager.endSkiWorkout() }
        }
    }
}

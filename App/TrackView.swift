import SkiTrackerKit
import SwiftUI

struct TrackView: View {
    @EnvironmentObject var store: SkiAppStore
    @State private var confirmingEnd = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                HStack {
                    Label("Stevens Pass", systemImage: "mountain.2.fill")
                        .font(.title2.bold())
                        .symbolRenderingMode(.hierarchical)
                    Spacer()
                    if store.watchConnected {
                        Label("Connected", systemImage: "applewatch")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("Apple Watch connected")
                    }
                }
                .padding(.vertical, 8)

                VStack(alignment: .leading, spacing: 22) {
                    HStack(spacing: 12) {
                        Label(store.liveState.title, systemImage: store.liveState.icon)
                            .font(.headline)
                            .padding(.horizontal, 14).padding(.vertical, 9)
                            .foregroundStyle(store.liveState == .idle ? .black : .white)
                            .background(store.liveState.color, in: Capsule())
                            .fixedSize()
                        Text(store.currentOrLastLabel)
                            .font(.headline)
                            .lineLimit(2).minimumScaleFactor(0.8)
                    }
                    AlpineMetric(title: "Vertical", value: Alpine.number(store.liveVerticalFeet),
                                 unit: "ft", icon: "arrow.down.right", size: 82)
                    Divider().overlay(.white.opacity(0.28))
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(store.liveRunCount.formatted())
                            .font(.system(size: 48, weight: .bold, design: .rounded))
                        Text(store.liveRunCount == 1 ? "Run" : "Runs").font(.title3.bold())
                    }
                    .monospacedDigit()
                    .accessibilityElement(children: .combine)
                }
                .alpineHero()

                HStack(spacing: 18) {
                    AlpineMetric(title: "Current", value: Alpine.number(store.liveSpeedMPH, digits: 1),
                                 unit: "mph", icon: "speedometer", size: 40)
                    Divider()
                    AlpineMetric(title: "Top Speed", value: Alpine.number(store.liveMaxSpeedMPH, digits: 1),
                                 unit: "mph", icon: "bolt.fill", size: 40)
                }
                .alpineCard(padding: 20)
                if let message = store.statusMessage {
                    Text(message).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .padding()
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            Button {
                if store.isTracking { confirmingEnd = true } else { store.startSkiDay() }
            } label: {
                Label(store.isTracking ? "End Day" : "Start Day",
                      systemImage: store.isTracking ? "stop.fill" : "figure.skiing.downhill")
                    .font(.title2.bold())
                    .frame(maxWidth: .infinity, minHeight: 58)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .tint(store.isTracking ? Color(red: 0.80, green: 0.04, blue: 0.19) : Alpine.lift)
            .padding(.horizontal).padding(.vertical, 12)
            .confirmationDialog("End this ski day?", isPresented: $confirmingEnd, titleVisibility: .visible) {
                Button("End Day", role: .destructive) { store.stopSkiDay() }
                Button("Keep Tracking", role: .cancel) {}
            }
        }
        .background(Alpine.background.ignoresSafeArea())
        .fontDesign(.rounded)
    }
}

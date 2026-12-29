import SkiTrackerKit
import SwiftUI

struct ResortPickerSheet: View {
    @EnvironmentObject var store: SkiAppStore
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var filtered: [SkiResort] {
        SkiResortCatalog.search(query)
    }

    private var groupedRegions: [(String, [SkiResort])] {
        let grouped = Dictionary(grouping: filtered) { resort -> String in
            resort.country == "US" ? resort.region : "\(resort.region), \(resort.country)"
        }
        return grouped.keys.sorted().map { ($0, grouped[$0] ?? []) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        store.autoDetectNearestResort()
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "location.fill")
                                .foregroundStyle(.white)
                                .frame(width: 34, height: 34)
                                .background(Alpine.lift, in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Auto-Detect Nearest Resort")
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                Text("Uses GPS to snap to the closest ski area")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if store.isDetectingResort {
                                ProgressView()
                            }
                        }
                    }
                }

                ForEach(groupedRegions, id: \.0) { region, resorts in
                    Section(region) {
                        ForEach(resorts) { resort in
                            Button {
                                store.selectResort(resort)
                                dismiss()
                            } label: {
                                HStack(spacing: 12) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 6) {
                                            Text(resort.name)
                                                .font(.headline)
                                                .foregroundStyle(.primary)
                                            if resort.isBundledOffline {
                                                Text("OFFLINE")
                                                    .font(.caption2.bold())
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(.cyan.opacity(0.18), in: Capsule())
                                                    .foregroundStyle(.primary)
                                            }
                                        }
                                        Text("\(resort.baseElevationFeet.formatted())–\(resort.summitElevationFeet.formatted()) ft · \(resort.verticalDropFeet.formatted()) ft vert")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .monospacedDigit()
                                    }
                                    Spacer()
                                    if resort.mtnPowderID != nil {
                                        Image(systemName: "dot.radiowaves.left.and.right")
                                            .font(.caption)
                                            .foregroundStyle(.green)
                                            .accessibilityLabel("Live lift feed supported")
                                    }
                                    if resort.id == store.selectedResort.id {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(Alpine.accent)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "Search resorts, states, or countries")
            .navigationTitle("Select Resort")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .fontDesign(.rounded)
    }
}

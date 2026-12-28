import SkiTrackerKit
import SwiftUI

struct MorningCheckView: View {
    @EnvironmentObject var store: SkiAppStore

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if let snapshot = store.morningCheck {
                        HStack {
                            Label("Stevens Pass", systemImage: "mountain.2.fill").font(.headline)
                            Spacer()
                            if store.isLoadingMorningCheck { ProgressView().controlSize(.small) }
                            if store.isDemo {
                                Text("Demo conditions").font(.caption.bold())
                            } else {
                                Text(snapshot.fetchedAt, style: .time).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        snow(snapshot)
                        avalanche(snapshot.nwac)
                        road(snapshot.wsdot)
                        cameras(snapshot.wsdot?.cameras ?? []).id(snapshot.fetchedAt)
                        if !snapshot.errors.isEmpty {
                            DisclosureGroup("Feed notices (\(snapshot.errors.count))") {
                                ForEach(snapshot.errors, id: \.self) { message in
                                    Text(message).frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            .font(.footnote).foregroundStyle(.secondary).alpineCard()
                        }
                    } else {
                        ProgressView("Checking Stevens Pass…").padding(.top, 80)
                    }
                }
                .padding()
            }
            .background(Alpine.background.ignoresSafeArea())
            .navigationTitle("Morning Check")
            .navigationBarTitleDisplayMode(.inline)
            .refreshable { await store.refreshMorningCheck() }
            .task {
                if store.morningCheck == nil || store.isDemo { await store.refreshMorningCheck() }
            }
        }
        .fontDesign(.rounded)
    }

    private func snow(_ snapshot: MorningCheckSnapshot) -> some View {
        let station = snapshot.snotel
        let forecast = snapshot.nws
        let temp = forecast?.currentTempF ?? station?.tempF
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("SNOTEL #791", systemImage: "snowflake")
                Spacer()
                Text(station?.latestDate ?? "Unavailable")
            }
            .font(.caption.bold()).foregroundStyle(Alpine.ice)
            HStack(alignment: .bottom) {
                AlpineMetric(title: "Snow depth", value: inches(station?.snowDepthInches), size: 50)
                AlpineMetric(title: "24h change", value: station?.snowDepth24hDeltaInches.map {
                    String(format: "%+.0f″", $0)
                } ?? "—", size: 50)
            }
            HStack(spacing: 20) {
                Label(temp.map { Alpine.number($0) + "°F" } ?? "—", systemImage: "thermometer.medium")
                Label(forecast?.windSpeedMPH.map { Alpine.number($0) + " mph" } ?? "—", systemImage: "wind")
            }
            .font(.headline).monospacedDigit()
            Divider().overlay(.white.opacity(0.25))
            Text(forecast == nil ? "NWS forecast unavailable" : "NWS · Snow forecast")
                .foregroundStyle(Alpine.ice).font(.caption.bold())
            HStack(alignment: .top, spacing: 8) {
                AlpineMetric(title: "Next 24h", value: inches(forecast?.snowfallNext24hInches), size: 23)
                AlpineMetric(title: "Next 48h", value: inches(forecast?.snowfallNext48hInches), size: 23)
                AlpineMetric(title: "Snow level", value: forecast?.snowLevelFeet.map { Alpine.number($0) } ?? "—",
                             unit: "ft", size: 23)
            }
        }
        .alpineHero()
    }

    private func inches(_ number: Double?) -> String {
        guard let number else { return "—" }
        return number.formatted(.number.precision(.fractionLength(0...1))) + "″"
    }

    private func avalanche(_ report: NWACForecast) -> some View {
        Link(destination: report.webURL) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("NWAC · Avalanche danger", systemImage: "exclamationmark.triangle.fill")
                    Spacer()
                    Image(systemName: "arrow.up.right")
                }
                .font(.headline)
                HStack(alignment: .top, spacing: 6) {
                    danger("Above treeline", report.upperDanger)
                    danger("Near treeline", report.middleDanger)
                    danger("Below treeline", report.lowerDanger)
                }
                Text(report.bottomLine).font(.subheadline).multilineTextAlignment(.leading)
            }
            .alpineCard()
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the full NWAC forecast for \(report.zoneName)")
    }

    private func danger(_ band: String, _ level: AvalancheDangerLevel) -> some View {
        let color: Color = switch level {
        case .unknown: Alpine.idle
        case .low: .green
        case .moderate: .yellow
        case .considerable: .orange
        case .high: Color(red: 0.78, green: 0.05, blue: 0.12)
        case .extreme: .black
        }
        return VStack(spacing: 6) {
            Text(band).font(.caption).foregroundStyle(.secondary)
            Text(level.label)
                .font(.caption.bold())
                .foregroundStyle(level == .extreme || level == .high ? .white : .black)
                .frame(maxWidth: .infinity).padding(.vertical, 7)
                .background(color, in: Capsule())
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
    }

    private func road(_ report: WSDOTPassReport?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("US-2 · WSDOT", systemImage: "car.fill").font(.headline)
            if let report {
                Text(report.roadCondition).font(.subheadline.weight(.medium))
                Divider()
                LabeledContent("Eastbound", value: report.eastboundAdvisory)
                LabeledContent("Westbound", value: report.westboundAdvisory)
            } else {
                Text("Pass report unavailable").foregroundStyle(.secondary)
            }
        }
        .font(.subheadline).alpineCard()
    }

    private func cameras(_ available: [WSDOTCamera]) -> some View {
        let east = available.first {
            $0.title.localizedCaseInsensitiveContains("Summit") && $0.title.localizedCaseInsensitiveContains("East")
        }
        let west = available.first { $0.title.localizedCaseInsensitiveContains("Ski Lodge") }
            ?? available.first { $0.title.localizedCaseInsensitiveContains("West Lodge") }
        return VStack(alignment: .leading, spacing: 12) {
            Label("Pass cameras", systemImage: "video.fill").font(.headline)
            camera("East Summit", east)
            camera("West Ski Lodge", west)
            ForEach(available.filter { $0.id != east?.id && $0.id != west?.id }) { other in
                camera(other.title, other)
            }
        }
    }

    private func camera(_ title: String, _ camera: WSDOTCamera?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.subheadline.bold())
            if let camera {
                Link(destination: camera.imageURL) {
                    AsyncImage(url: camera.imageURL) { phase in
                        switch phase {
                        case .success(let image): image.resizable().scaledToFit()
                        case .failure: Label("Preview unavailable · Open camera", systemImage: "arrow.up.right")
                        default: ProgressView().frame(height: 110)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
            } else {
                Text("Camera unavailable").foregroundStyle(.secondary)
            }
        }
        .font(.footnote).alpineCard(padding: 12)
    }
}

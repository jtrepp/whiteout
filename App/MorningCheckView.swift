import SkiTrackerKit
import SwiftUI

struct MorningCheckView: View {
    @EnvironmentObject var store: SkiAppStore
    @State private var showingResortPicker = false
    @State private var showingLiftSheet = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    resortBanner
                    if let snapshot = store.morningCheck {
                        weatherHero(snapshot)
                        if let lifts = store.liftStatuses, !lifts.lifts.isEmpty {
                            liftSummaryCard(lifts)
                        }
                        if let nwac = snapshot.nwac {
                            avalancheCard(nwac)
                        }
                        if let snotel = snapshot.snotel {
                            snotelCard(snotel, label: snapshot.snotelLabel)
                        }
                        if let wsdot = snapshot.wsdot {
                            roadCard(wsdot, label: snapshot.wsdotLabel)
                        }
                        camerasSection(resortCams: store.selectedResort.webcams, passCams: snapshot.wsdot?.cameras ?? [])
                    } else if store.isLoadingMorningCheck {
                        ProgressView("Checking \(store.selectedResort.name)…")
                            .padding(.top, 48)
                    } else {
                        ContentUnavailableView(
                            "Morning Check",
                            systemImage: "snowflake",
                            description: Text("Pull down to load live weather, lifts, and webcams for \(store.selectedResort.name).")
                        )
                    }
                }
                .padding()
            }
            .background(Alpine.background.ignoresSafeArea())
            .navigationTitle("Morning Check")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showingResortPicker = true
                    } label: {
                        Label("Resort", systemImage: "mountain.2.fill")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await store.refreshMorningCheck() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
            .refreshable {
                await store.refreshMorningCheck()
            }
            .task(id: store.selectedResort.id) {
                if store.morningCheck?.resortID != store.selectedResort.id {
                    await store.refreshMorningCheck()
                }
            }
            .sheet(isPresented: $showingResortPicker) {
                ResortPickerSheet()
            }
            .sheet(isPresented: $showingLiftSheet) {
                LiftStatusSheet()
            }
        }
        .fontDesign(.rounded)
    }

    // MARK: - Resort Header

    private var resortBanner: some View {
        Button {
            showingResortPicker = true
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.selectedResort.name)
                        .font(.title3.bold())
                        .foregroundStyle(.primary)
                    Text("\(store.selectedResort.region) · \(store.selectedResort.baseElevationFeet.formatted())–\(store.selectedResort.summitElevationFeet.formatted()) ft")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer()
                Label("Switch", systemImage: "chevron.up.chevron.down")
                    .font(.caption.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.thinMaterial, in: Capsule())
            }
            .alpineCard(padding: 14)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Universal Weather Card (Open-Meteo + US NWS)

    private func weatherHero(_ snapshot: MorningCheckSnapshot) -> some View {
        let meteo = snapshot.openMeteo
        let nws = snapshot.nws
        let temp = nws?.currentTempF ?? meteo?.currentTempF
        let wind = nws?.windSpeedMPH ?? meteo?.windSpeedMPH
        let snow24 = nws?.snowfallNext24hInches ?? meteo?.snowfallNext24hInches ?? 0
        let snowExtended = nws?.snowfallNext48hInches ?? meteo?.snowfallNext72hInches ?? 0
        let snowExtLabel = nws != nil ? "48h Snow" : "72h Snow"
        let freezeFt = nws?.snowLevelFeet ?? meteo?.freezingLevelFeet
        let sourceLabel = nws != nil ? "Open-Meteo + NWS" : "Open-Meteo"

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(meteo?.weatherSummary ?? "Mountain Forecast", systemImage: "cloud.snow.fill")
                    .font(.subheadline.bold())
                Spacer()
                Text(sourceLabel)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.75))
            }

            HStack(alignment: .firstTextBaseline) {
                Text(temp.map { "\(Int($0.rounded()))°F" } ?? "—")
                    .font(.system(size: 48, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(Alpine.number(snow24, digits: 1))\"")
                        .font(.title2.bold())
                        .monospacedDigit()
                    Text("Next 24h snow")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.78))
                }
            }

            HStack {
                weatherMini(snowExtLabel, "\(Alpine.number(snowExtended, digits: 1))\"")
                Spacer()
                weatherMini("Wind", wind.map { "\(Int($0.rounded())) mph" } ?? "—")
                Spacer()
                weatherMini("Snow Level", freezeFt.map { "\(Int($0.rounded()).formatted()) ft" } ?? "—")
            }
        }
        .alpineHero()
    }

    private func weatherMini(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption2).foregroundStyle(.white.opacity(0.72))
            Text(value).font(.subheadline.bold()).monospacedDigit()
        }
    }

    // MARK: - Live Lift Status Summary

    private func liftSummaryCard(_ snap: LiftStatusSnapshot) -> some View {
        Button {
            showingLiftSheet = true
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Live Lifts · \(snap.source)", systemImage: "cablecar.fill")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 14) {
                    liftPill("\(snap.openCount) Open", color: .green)
                    if snap.holdCount > 0 { liftPill("\(snap.holdCount) Hold", color: .orange) }
                    liftPill("\(snap.closedCount) Closed", color: .red)
                    Spacer()
                }
            }
            .alpineCard()
        }
        .buttonStyle(.plain)
    }

    private func liftPill(_ text: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text).font(.caption.bold()).monospacedDigit()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(color.opacity(0.14), in: Capsule())
    }

    // MARK: - Optional Regional Adapters (NWAC, SNOTEL, WSDOT)

    private func avalancheCard(_ report: NWACForecast) -> some View {
        Link(destination: report.webURL) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Avalanche · \(report.zoneName)", systemImage: "exclamationmark.triangle.fill")
                        .font(.headline)
                    Spacer()
                    Image(systemName: "arrow.up.right").font(.caption.bold()).foregroundStyle(.secondary)
                }
                HStack(spacing: 10) {
                    danger("Above treeline", report.upperDanger)
                    danger("Near treeline", report.middleDanger)
                    danger("Below treeline", report.lowerDanger)
                }
                Text(report.bottomLine)
                    .font(.subheadline)
                    .multilineTextAlignment(.leading)
            }
            .alpineCard()
        }
        .buttonStyle(.plain)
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
    }

    private func snotelCard(_ report: SNOTELReport, label: String?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(label ?? "SNOTEL \(report.stationId)", systemImage: "ruler.fill").font(.headline)
            HStack {
                if let depth = report.snowDepthInches {
                    LabeledContent("Base Depth", value: "\(Int(depth.rounded()))\"")
                }
                if let delta = report.snowDepth24hDeltaInches {
                    LabeledContent("24h Change", value: delta >= 0 ? "+\(Int(delta.rounded()))\"" : "\(Int(delta.rounded()))\"")
                }
            }
            if let swe = report.sweInches {
                LabeledContent("Snow Water Eq.", value: "\(Alpine.number(swe, digits: 1))\"")
            }
        }
        .font(.subheadline).monospacedDigit().alpineCard()
    }

    private func roadCard(_ report: WSDOTPassReport, label: String?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(label ?? report.passName, systemImage: "car.fill").font(.headline)
            Text(report.roadCondition).font(.subheadline.weight(.medium))
            Divider()
            LabeledContent("Eastbound", value: report.eastboundAdvisory)
            LabeledContent("Westbound", value: report.westboundAdvisory)
        }
        .font(.subheadline).alpineCard()
    }

    // MARK: - Resort Webcams + Regional Pass Cameras

    private func camerasSection(resortCams: [ResortWebcam], passCams: [WSDOTCamera]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if !resortCams.isEmpty {
                Label("\(store.selectedResort.name) Webcams", systemImage: "video.fill")
                    .font(.headline)
                    .padding(.horizontal, 4)

                ForEach(resortCams) { cam in
                    Link(destination: cam.pageURL) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(cam.title).font(.subheadline.bold()).foregroundStyle(.primary)
                                    Text(cam.source).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Label("Open", systemImage: "arrow.up.right")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Alpine.lift.opacity(0.14), in: Capsule())
                            }
                            if let imgURL = cam.imageURL {
                                AsyncImage(url: imgURL) { phase in
                                    switch phase {
                                    case .success(let image): image.resizable().scaledToFit()
                                    case .failure: EmptyView()
                                    default: ProgressView().frame(height: 90)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                        }
                        .alpineCard(padding: 14)
                    }
                    .buttonStyle(.plain)
                }
            }

            if !passCams.isEmpty {
                Label("Regional Pass Cameras", systemImage: "road.lanes")
                    .font(.headline)
                    .padding(.horizontal, 4)
                    .padding(.top, 4)

                ForEach(passCams) { cam in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(cam.title).font(.subheadline.bold())
                        Link(destination: cam.imageURL) {
                            AsyncImage(url: cam.imageURL) { phase in
                                switch phase {
                                case .success(let image): image.resizable().scaledToFit()
                                case .failure: Label("Preview unavailable · Open camera", systemImage: "arrow.up.right")
                                default: ProgressView().frame(height: 110)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                    }
                    .font(.footnote)
                    .alpineCard(padding: 12)
                }
            }
        }
    }
}

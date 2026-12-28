import Foundation

public struct NWSForecast: Codable, Equatable, Sendable {
    public var currentTempF: Double?
    public var windSpeedMPH: Double?
    public var snowfallNext24hInches: Double
    public var snowfallNext48hInches: Double
    public var snowLevelFeet: Double?
    public var precipChancePercent: Double?
    public var fetchedAt: Date
}

public struct SNOTELReport: Codable, Equatable, Sendable {
    public var stationId: String
    public var latestDate: String
    public var snowDepthInches: Double?
    public var snowDepth24hDeltaInches: Double?
    public var sweInches: Double?
    public var tempF: Double?
    public var seasonPrecipInches: Double?
}

public enum AvalancheDangerLevel: Int, Codable, Equatable, Sendable {
    case unknown = 0
    case low = 1
    case moderate = 2
    case considerable = 3
    case high = 4
    case extreme = 5

    public var label: String {
        switch self {
        case .unknown: return "No Rating"
        case .low: return "Low (1)"
        case .moderate: return "Moderate (2)"
        case .considerable: return "Considerable (3)"
        case .high: return "High (4)"
        case .extreme: return "Extreme (5)"
        }
    }
}

public struct NWACForecast: Codable, Equatable, Sendable {
    public var zoneName: String
    public var upperDanger: AvalancheDangerLevel
    public var middleDanger: AvalancheDangerLevel
    public var lowerDanger: AvalancheDangerLevel
    public var bottomLine: String
    public var publishedAt: String?
    public var webURL: URL

    public var maxDanger: AvalancheDangerLevel {
        AvalancheDangerLevel(rawValue: max(upperDanger.rawValue, max(middleDanger.rawValue, lowerDanger.rawValue))) ?? .unknown
    }

    public static var fallback: NWACForecast {
        NWACForecast(
            zoneName: "Stevens Pass",
            upperDanger: .unknown,
            middleDanger: .unknown,
            lowerDanger: .unknown,
            bottomLine: "Live NWAC feed unavailable — tap to open nwac.us.",
            publishedAt: nil,
            webURL: URL(string: "https://nwac.us/forecasts/avalanche/stevens-pass")!
        )
    }
}

public struct WSDOTCamera: Codable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var title: String
    public var imageURL: URL
    public var direction: String?
}

public struct WSDOTPassReport: Codable, Equatable, Sendable {
    public var passName: String
    public var elevationFeet: Int
    public var weather: String
    public var roadCondition: String
    public var eastboundAdvisory: String
    public var westboundAdvisory: String
    public var cameras: [WSDOTCamera]
}

public struct MorningCheckSnapshot: Codable, Equatable, Sendable {
    public var fetchedAt: Date
    public var nws: NWSForecast?
    public var snotel: SNOTELReport?
    public var nwac: NWACForecast
    public var wsdot: WSDOTPassReport?
    public var errors: [String]
}

public enum MorningCheckFeeds {
    public static let nwsURL = URL(string: "https://api.weather.gov/gridpoints/SEW/165,67")!
    public static let nwacURL = URL(string: "https://api.avalanche.org/v2/public/product?type=forecast&center_id=NWAC&zone_id=3024")!
    public static let wsdotPassURL = URL(string: "https://data.wsdot.wa.gov/arcgis/rest/services/TravelInformation/TravelInfoMtPassReports/FeatureServer/0/query?where=PassName%20LIKE%20'%25Stevens%25'&outFields=*&f=json")!
    public static let wsdotCamerasURL = URL(string: "https://data.wsdot.wa.gov/arcgis/rest/services/TravelInformation/TravelInfoCamerasWeather/FeatureServer/0/query?where=CameraTitle%20LIKE%20'%25Stevens%20Pass%25'&outFields=*&f=json")!
    public static let userAgent = "Whiteout/1.0"

    public static func snotelURL(endingOn endDate: Date = Date(), daysBack: Int = 4) -> URL {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "America/Los_Angeles")
        f.dateFormat = "yyyy-MM-dd"
        let endStr = f.string(from: endDate)
        let beginDate = Calendar.current.date(byAdding: .day, value: -daysBack, to: endDate) ?? endDate
        let beginStr = f.string(from: beginDate)
        return URL(string: "https://wcc.sc.egov.usda.gov/awdbRestApi/services/v1/data?stationTriplets=791:WA:SNTL&elements=SNWD,WTEQ,TOBS,PREC&duration=DAILY&beginDate=\(beginStr)&endDate=\(endStr)")!
    }

    public static func fetchSnapshot(session: URLSession = .shared, now: Date = Date()) async -> MorningCheckSnapshot {
        async let nwsResult = fetchNWS(session: session, now: now)
        async let snotelResult = fetchSNOTEL(session: session, now: now)
        async let nwacResult = fetchNWAC(session: session)
        async let wsdotResult = fetchWSDOT(session: session)

        var errors: [String] = []
        var nws: NWSForecast?
        do { nws = try await nwsResult } catch { errors.append("NWS: \(error.localizedDescription)") }

        var snotel: SNOTELReport?
        do { snotel = try await snotelResult } catch { errors.append("SNOTEL: \(error.localizedDescription)") }

        let nwac: NWACForecast
        do {
            nwac = try await nwacResult
        } catch {
            errors.append("NWAC: \(error.localizedDescription)")
            nwac = .fallback
        }

        var wsdot: WSDOTPassReport?
        do { wsdot = try await wsdotResult } catch { errors.append("WSDOT: \(error.localizedDescription)") }

        return MorningCheckSnapshot(fetchedAt: now, nws: nws, snotel: snotel, nwac: nwac, wsdot: wsdot, errors: errors)
    }

    public static func fetchNWS(session: URLSession = .shared, now: Date = Date()) async throws -> NWSForecast {
        var req = URLRequest(url: nwsURL)
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("application/geo+json", forHTTPHeaderField: "Accept")
        let (data, _) = try await session.data(for: req)
        return try parseNWS(data: data, now: now)
    }

    public static func fetchSNOTEL(session: URLSession = .shared, now: Date = Date()) async throws -> SNOTELReport {
        let (data, _) = try await session.data(from: snotelURL(endingOn: now))
        return try parseSNOTEL(data: data)
    }

    public static func fetchNWAC(session: URLSession = .shared) async throws -> NWACForecast {
        var req = URLRequest(url: nwacURL)
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let (data, _) = try await session.data(for: req)
        return try parseNWAC(data: data)
    }

    public static func fetchWSDOT(session: URLSession = .shared) async throws -> WSDOTPassReport {
        async let passData = session.data(from: wsdotPassURL).0
        async let camData = session.data(from: wsdotCamerasURL).0
        return try parseWSDOT(passData: await passData, cameraData: await camData)
    }

    public static func parseNWS(data: Data, now: Date = Date()) throws -> NWSForecast {
        struct NWSResponse: Decodable {
            struct Props: Decodable {
                let temperature: Series?
                let windSpeed: Series?
                let snowfallAmount: Series?
                let snowLevel: Series?
                let probabilityOfPrecipitation: Series?
            }
            struct Series: Decodable {
                let uom: String?
                let values: [Entry]
            }
            struct Entry: Decodable {
                let validTime: String
                let value: Double?
            }
            let properties: Props
        }

        let decoded = try JSONDecoder().decode(NWSResponse.self, from: data)
        let p = decoded.properties

        func currentValue(_ series: NWSResponse.Series?) -> Double? {
            guard let values = series?.values else { return nil }
            for entry in values {
                if let (start, end) = parseValidTime(entry.validTime), start <= now && now < end, let v = entry.value {
                    return v
                }
            }
            return values.first(where: { $0.value != nil })?.value
        }

        func sumWindow(_ series: NWSResponse.Series?, hours: Double) -> Double {
            guard let values = series?.values else { return 0 }
            let endWindow = now.addingTimeInterval(hours * 3600)
            var total = 0.0
            for entry in values {
                guard let v = entry.value, let (start, end) = parseValidTime(entry.validTime) else { continue }
                if end > now && start < endWindow {
                    total += v
                }
            }
            return total
        }

        let tempC = currentValue(p.temperature)
        let tempF = tempC.map { $0 * 9.0 / 5.0 + 32.0 }
        let windKMH = currentValue(p.windSpeed)
        let windMPH = windKMH.map { $0 * 0.621371 }
        let snow24mm = sumWindow(p.snowfallAmount, hours: 24)
        let snow48mm = sumWindow(p.snowfallAmount, hours: 48)
        let snowLevelM = currentValue(p.snowLevel)
        let snowLevelFt = snowLevelM.map { $0 * 3.28084 }
        let pop = currentValue(p.probabilityOfPrecipitation)

        return NWSForecast(
            currentTempF: tempF,
            windSpeedMPH: windMPH,
            snowfallNext24hInches: snow24mm / 25.4,
            snowfallNext48hInches: snow48mm / 25.4,
            snowLevelFeet: snowLevelFt,
            precipChancePercent: pop,
            fetchedAt: now
        )
    }

    static func parseValidTime(_ raw: String) -> (Date, Date)? {
        let parts = raw.split(separator: "/")
        guard parts.count == 2,
              let start = GPXCodec.parseISO8601(String(parts[0])) else { return nil }
        let dur = parseISO8601Duration(String(parts[1]))
        return (start, start.addingTimeInterval(dur))
    }

    private static func parseISO8601Duration(_ s: String) -> TimeInterval {
        var total: TimeInterval = 0
        var num = ""
        var inTime = false
        for ch in s {
            if ch == "P" { continue }
            if ch == "T" { inTime = true; continue }
            if ch.isNumber {
                num.append(ch)
            } else if let n = Double(num) {
                switch (inTime, ch) {
                case (false, "D"): total += n * 86400
                case (true, "H"): total += n * 3600
                case (true, "M"): total += n * 60
                case (true, "S"): total += n
                default: break
                }
                num = ""
            }
        }
        return total > 0 ? total : 3600
    }

    public static func parseSNOTEL(data: Data) throws -> SNOTELReport {
        struct Station: Decodable {
            let stationTriplet: String
            let data: [ElementBlock]
        }
        struct ElementBlock: Decodable {
            struct Element: Decodable { let elementCode: String }
            struct Point: Decodable { let date: String; let value: Double? }
            let stationElement: Element
            let values: [Point]
        }

        let stations = try JSONDecoder().decode([Station].self, from: data)
        guard let st = stations.first else {
            throw NSError(domain: "MorningCheckFeeds", code: 2, userInfo: [NSLocalizedDescriptionKey: "Empty SNOTEL response"])
        }

        func series(_ code: String) -> [(String, Double)] {
            guard let block = st.data.first(where: { $0.stationElement.elementCode == code }) else { return [] }
            return block.values.compactMap { pt in pt.value.map { (pt.date, $0) } }
        }

        let snwd = series("SNWD")
        let wteq = series("WTEQ")
        let tobs = series("TOBS")
        let prec = series("PREC")

        let latestDepth = snwd.last?.1
        let delta24h: Double? = snwd.count >= 2 ? (snwd[snwd.count - 1].1 - snwd[snwd.count - 2].1) : nil
        let latestDate = snwd.last?.0 ?? tobs.last?.0 ?? ""

        return SNOTELReport(
            stationId: st.stationTriplet,
            latestDate: latestDate,
            snowDepthInches: latestDepth,
            snowDepth24hDeltaInches: delta24h,
            sweInches: wteq.last?.1,
            tempF: tobs.last?.1,
            seasonPrecipInches: prec.last?.1
        )
    }

    public static func parseNWAC(data: Data) throws -> NWACForecast {
        struct NWACResponse: Decodable {
            struct Danger: Decodable {
                let lower: Int?
                let middle: Int?
                let upper: Int?
                let valid_day: String?
            }
            struct Zone: Decodable {
                let name: String?
                let url: String?
            }
            let published_time: String?
            let bottom_line: String?
            let danger: [Danger]?
            let forecast_zone: [Zone]?
        }

        let decoded = try JSONDecoder().decode(NWACResponse.self, from: data)
        let current = decoded.danger?.first(where: { $0.valid_day == "current" }) ?? decoded.danger?.first
        let zone = decoded.forecast_zone?.first
        let url = zone?.url.flatMap(URL.init(string:)) ?? URL(string: "https://nwac.us/forecasts/avalanche/stevens-pass")!
        let cleanBottom = stripHTML(decoded.bottom_line ?? "")

        return NWACForecast(
            zoneName: zone?.name ?? "Stevens Pass",
            upperDanger: AvalancheDangerLevel(rawValue: current?.upper ?? 0) ?? .unknown,
            middleDanger: AvalancheDangerLevel(rawValue: current?.middle ?? 0) ?? .unknown,
            lowerDanger: AvalancheDangerLevel(rawValue: current?.lower ?? 0) ?? .unknown,
            bottomLine: cleanBottom.isEmpty ? "Tap to read full NWAC forecast." : cleanBottom,
            publishedAt: decoded.published_time,
            webURL: url
        )
    }

    private static func stripHTML(_ html: String) -> String {
        html.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func parseWSDOT(passData: Data, cameraData: Data) throws -> WSDOTPassReport {
        struct PassResp: Decodable {
            struct Feature: Decodable {
                struct Attrs: Decodable {
                    let PassName: String?
                    let Elevation: Int?
                    let Weather: String?
                    let RoadCondition: String?
                    let PublicMessage1: String?
                    let PublicMessage2: String?
                }
                let attributes: Attrs
            }
            let features: [Feature]
        }
        struct CamResp: Decodable {
            struct Feature: Decodable {
                struct Attrs: Decodable {
                    let OBJECTID: Int
                    let CameraTitle: String?
                    let ImageURL: String?
                    let CompassDirection: String?
                }
                let attributes: Attrs
            }
            let features: [Feature]
        }

        let pass = try JSONDecoder().decode(PassResp.self, from: passData)
        guard let attr = pass.features.first?.attributes else {
            throw NSError(domain: "MorningCheckFeeds", code: 3, userInfo: [NSLocalizedDescriptionKey: "No Stevens Pass WSDOT record"])
        }

        let camsDecoded = try? JSONDecoder().decode(CamResp.self, from: cameraData)
        let cameras: [WSDOTCamera] = (camsDecoded?.features ?? []).compactMap { f in
            guard let title = f.attributes.CameraTitle,
                  title.localizedCaseInsensitiveContains("Stevens Pass"),
                  let urlStr = f.attributes.ImageURL,
                  let url = URL(string: urlStr) else { return nil }
            return WSDOTCamera(id: f.attributes.OBJECTID, title: title, imageURL: url, direction: f.attributes.CompassDirection)
        }

        return WSDOTPassReport(
            passName: attr.PassName ?? "Stevens Pass US 2",
            elevationFeet: attr.Elevation ?? 4061,
            weather: (attr.Weather ?? "Unknown").trimmingCharacters(in: .whitespacesAndNewlines),
            roadCondition: (attr.RoadCondition ?? "Unknown").trimmingCharacters(in: .whitespacesAndNewlines),
            eastboundAdvisory: (attr.PublicMessage1 ?? "No restrictions").trimmingCharacters(in: .whitespacesAndNewlines),
            westboundAdvisory: (attr.PublicMessage2 ?? "No restrictions").trimmingCharacters(in: .whitespacesAndNewlines),
            cameras: cameras
        )
    }
}

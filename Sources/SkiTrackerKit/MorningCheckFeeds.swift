import Foundation

public struct OpenMeteoForecast: Codable, Equatable, Sendable {
    public var currentTempF: Double?
    public var windSpeedMPH: Double?
    public var currentSnowfallInches: Double
    public var weatherCode: Int
    public var weatherSummary: String
    public var snowfallNext24hInches: Double
    public var snowfallNext72hInches: Double
    public var highTempF: Double?
    public var lowTempF: Double?
    public var precipChancePercent: Double?
    public var freezingLevelFeet: Double?
    public var fetchedAt: Date

    public init(
        currentTempF: Double?,
        windSpeedMPH: Double?,
        currentSnowfallInches: Double,
        weatherCode: Int,
        weatherSummary: String,
        snowfallNext24hInches: Double,
        snowfallNext72hInches: Double,
        highTempF: Double?,
        lowTempF: Double?,
        precipChancePercent: Double?,
        freezingLevelFeet: Double?,
        fetchedAt: Date
    ) {
        self.currentTempF = currentTempF
        self.windSpeedMPH = windSpeedMPH
        self.currentSnowfallInches = currentSnowfallInches
        self.weatherCode = weatherCode
        self.weatherSummary = weatherSummary
        self.snowfallNext24hInches = snowfallNext24hInches
        self.snowfallNext72hInches = snowfallNext72hInches
        self.highTempF = highTempF
        self.lowTempF = lowTempF
        self.precipChancePercent = precipChancePercent
        self.freezingLevelFeet = freezingLevelFeet
        self.fetchedAt = fetchedAt
    }

    public static func describeWMO(_ code: Int) -> String {
        switch code {
        case 0: return "Clear Sky"
        case 1, 2: return "Partly Cloudy"
        case 3: return "Overcast"
        case 45, 48: return "Fog / Freezing Fog"
        case 51, 53, 55, 56, 57: return "Drizzle"
        case 61, 63, 65, 66, 67: return "Rain"
        case 71, 73, 75, 77: return "Snowfall"
        case 80, 81, 82: return "Rain Showers"
        case 85, 86: return "Snow Showers"
        case 95, 96, 99: return "Thunderstorm"
        default: return "Alpine Conditions"
        }
    }
}

public struct NWSForecast: Codable, Equatable, Sendable {
    public var currentTempF: Double?
    public var windSpeedMPH: Double?
    public var snowfallNext24hInches: Double
    public var snowfallNext48hInches: Double
    public var snowLevelFeet: Double?
    public var precipChancePercent: Double?
    public var fetchedAt: Date

    public init(
        currentTempF: Double?,
        windSpeedMPH: Double?,
        snowfallNext24hInches: Double,
        snowfallNext48hInches: Double,
        snowLevelFeet: Double?,
        precipChancePercent: Double?,
        fetchedAt: Date
    ) {
        self.currentTempF = currentTempF
        self.windSpeedMPH = windSpeedMPH
        self.snowfallNext24hInches = snowfallNext24hInches
        self.snowfallNext48hInches = snowfallNext48hInches
        self.snowLevelFeet = snowLevelFeet
        self.precipChancePercent = precipChancePercent
        self.fetchedAt = fetchedAt
    }
}

public struct SNOTELReport: Codable, Equatable, Sendable {
    public var stationId: String
    public var latestDate: String
    public var snowDepthInches: Double?
    public var snowDepth24hDeltaInches: Double?
    public var sweInches: Double?
    public var tempF: Double?
    public var seasonPrecipInches: Double?

    public init(
        stationId: String,
        latestDate: String,
        snowDepthInches: Double?,
        snowDepth24hDeltaInches: Double?,
        sweInches: Double?,
        tempF: Double?,
        seasonPrecipInches: Double?
    ) {
        self.stationId = stationId
        self.latestDate = latestDate
        self.snowDepthInches = snowDepthInches
        self.snowDepth24hDeltaInches = snowDepth24hDeltaInches
        self.sweInches = sweInches
        self.tempF = tempF
        self.seasonPrecipInches = seasonPrecipInches
    }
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

    public init(
        zoneName: String,
        upperDanger: AvalancheDangerLevel,
        middleDanger: AvalancheDangerLevel,
        lowerDanger: AvalancheDangerLevel,
        bottomLine: String,
        publishedAt: String?,
        webURL: URL
    ) {
        self.zoneName = zoneName
        self.upperDanger = upperDanger
        self.middleDanger = middleDanger
        self.lowerDanger = lowerDanger
        self.bottomLine = bottomLine
        self.publishedAt = publishedAt
        self.webURL = webURL
    }

    public var maxDanger: AvalancheDangerLevel {
        AvalancheDangerLevel(rawValue: max(upperDanger.rawValue, max(middleDanger.rawValue, lowerDanger.rawValue))) ?? .unknown
    }

    public static func fallback(zoneName: String = "Stevens Pass", webSlug: String = "stevens-pass") -> NWACForecast {
        NWACForecast(
            zoneName: zoneName,
            upperDanger: .unknown,
            middleDanger: .unknown,
            lowerDanger: .unknown,
            bottomLine: "Live NWAC feed unavailable — tap to open nwac.us.",
            publishedAt: nil,
            webURL: URL(string: "https://nwac.us/forecasts/avalanche/\(webSlug)")!
        )
    }

    public static var fallback: NWACForecast {
        fallback(zoneName: "Stevens Pass", webSlug: "stevens-pass")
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

    public init(
        passName: String,
        elevationFeet: Int,
        weather: String,
        roadCondition: String,
        eastboundAdvisory: String,
        westboundAdvisory: String,
        cameras: [WSDOTCamera]
    ) {
        self.passName = passName
        self.elevationFeet = elevationFeet
        self.weather = weather
        self.roadCondition = roadCondition
        self.eastboundAdvisory = eastboundAdvisory
        self.westboundAdvisory = westboundAdvisory
        self.cameras = cameras
    }
}

public struct MorningCheckSnapshot: Codable, Equatable, Sendable {
    public var resortID: String
    public var resortName: String
    public var fetchedAt: Date
    public var openMeteo: OpenMeteoForecast?
    public var nws: NWSForecast?
    public var snotel: SNOTELReport?
    public var snotelLabel: String?
    public var nwac: NWACForecast?
    public var wsdot: WSDOTPassReport?
    public var wsdotLabel: String?
    public var errors: [String]

    public init(
        resortID: String = SkiResortCatalog.defaultResortID,
        resortName: String = "Stevens Pass",
        fetchedAt: Date,
        openMeteo: OpenMeteoForecast? = nil,
        nws: NWSForecast? = nil,
        snotel: SNOTELReport? = nil,
        snotelLabel: String? = nil,
        nwac: NWACForecast? = nil,
        wsdot: WSDOTPassReport? = nil,
        wsdotLabel: String? = nil,
        errors: [String] = []
    ) {
        self.resortID = resortID
        self.resortName = resortName
        self.fetchedAt = fetchedAt
        self.openMeteo = openMeteo
        self.nws = nws
        self.snotel = snotel
        self.snotelLabel = snotelLabel
        self.nwac = nwac
        self.wsdot = wsdot
        self.wsdotLabel = wsdotLabel
        self.errors = errors
    }
}

public enum MorningCheckFeeds {
    public static let nwsURL = URL(string: "https://api.weather.gov/gridpoints/SEW/165,67")!
    public static let nwacURL = URL(string: "https://api.avalanche.org/v2/public/product?type=forecast&center_id=NWAC&zone_id=3024")!
    public static let wsdotPassURL = URL(string: "https://data.wsdot.wa.gov/arcgis/rest/services/TravelInformation/TravelInfoMtPassReports/FeatureServer/0/query?where=PassName%20LIKE%20'%25Stevens%25'&outFields=*&f=json")!
    public static let wsdotCamerasURL = URL(string: "https://data.wsdot.wa.gov/arcgis/rest/services/TravelInformation/TravelInfoCamerasWeather/FeatureServer/0/query?where=CameraTitle%20LIKE%20'%25Stevens%20Pass%25'&outFields=*&f=json")!
    public static let userAgent = "Whiteout/1.0 (https://github.com/jtrepp/whiteout)"

    public static func openMeteoURL(latitude: Double, longitude: Double) -> URL {
        let lat = String(format: "%.4f", latitude)
        let lon = String(format: "%.4f", longitude)
        return URL(string: "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&current=temperature_2m,wind_speed_10m,snowfall,weather_code&daily=snowfall_sum,temperature_2m_max,temperature_2m_min,precipitation_probability_max&hourly=freezing_level_height&temperature_unit=fahrenheit&wind_speed_unit=mph&precipitation_unit=inch&timezone=auto&forecast_days=3")!
    }

    public static func snotelURL(
        stationTriplet: String = "791:WA:SNTL",
        endingOn endDate: Date = Date(),
        daysBack: Int = 4
    ) -> URL {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "America/Los_Angeles")
        f.dateFormat = "yyyy-MM-dd"
        let endStr = f.string(from: endDate)
        let beginDate = Calendar.current.date(byAdding: .day, value: -daysBack, to: endDate) ?? endDate
        let beginStr = f.string(from: beginDate)
        let encoded = stationTriplet.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? stationTriplet
        return URL(string: "https://wcc.sc.egov.usda.gov/awdbRestApi/services/v1/data?stationTriplets=\(encoded)&elements=SNWD,WTEQ,TOBS,PREC&duration=DAILY&beginDate=\(beginStr)&endDate=\(endStr)")!
    }

    /// Fetches weather + optional regional adapters for any selected resort.
    public static func fetchSnapshot(
        for resort: SkiResort = SkiResortCatalog.defaultResort,
        session: URLSession = .shared,
        now: Date = Date()
    ) async -> MorningCheckSnapshot {
        var errors: [String] = []

        async let meteoTask: OpenMeteoForecast? = {
            do {
                return try await fetchOpenMeteo(latitude: resort.latitude, longitude: resort.longitude, session: session, now: now)
            } catch {
                return nil
            }
        }()

        async let nwsTask: NWSForecast? = {
            guard resort.country == "US" else { return nil }
            return try? await fetchNWS(latitude: resort.latitude, longitude: resort.longitude, session: session, now: now)
        }()

        let adapter = resort.regionalAdapter

        async let snotelTask: SNOTELReport? = {
            guard let triplet = adapter?.snotelStationTriplet else { return nil }
            return try? await fetchSNOTEL(stationTriplet: triplet, session: session, now: now)
        }()

        async let nwacTask: NWACForecast? = {
            guard let zoneID = adapter?.nwacZoneID else { return nil }
            let zoneName = adapter?.nwacZoneName ?? resort.name
            let slug = adapter?.nwacWebSlug ?? resort.id
            do {
                return try await fetchNWAC(zoneID: zoneID, fallbackZoneName: zoneName, fallbackSlug: slug, session: session)
            } catch {
                return NWACForecast.fallback(zoneName: zoneName, webSlug: slug)
            }
        }()

        async let wsdotTask: WSDOTPassReport? = {
            guard let passKeyword = adapter?.wsdotPassKeyword,
                  let camKeyword = adapter?.wsdotCameraKeyword else { return nil }
            return try? await fetchWSDOT(passKeyword: passKeyword, cameraKeyword: camKeyword, session: session)
        }()

        let openMeteo = await meteoTask
        let nws = await nwsTask
        let snotel = await snotelTask
        let nwac = await nwacTask
        let wsdot = await wsdotTask

        if openMeteo == nil && nws == nil {
            errors.append("Weather feeds temporarily unavailable.")
        }

        return MorningCheckSnapshot(
            resortID: resort.id,
            resortName: resort.name,
            fetchedAt: now,
            openMeteo: openMeteo,
            nws: nws,
            snotel: snotel,
            snotelLabel: adapter?.snotelStationName,
            nwac: nwac,
            wsdot: wsdot,
            wsdotLabel: adapter?.wsdotLabel,
            errors: errors
        )
    }

    // MARK: - Open-Meteo (Global)

    public static func fetchOpenMeteo(
        latitude: Double,
        longitude: Double,
        session: URLSession = .shared,
        now: Date = Date()
    ) async throws -> OpenMeteoForecast {
        var req = URLRequest(url: openMeteoURL(latitude: latitude, longitude: longitude))
        req.timeoutInterval = 12
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let (data, _) = try await session.data(for: req)
        return try parseOpenMeteo(data: data, now: now)
    }

    public static func parseOpenMeteo(data: Data, now: Date = Date()) throws -> OpenMeteoForecast {
        struct Response: Decodable {
            struct Current: Decodable {
                let temperature_2m: Double?
                let wind_speed_10m: Double?
                let snowfall: Double?
                let weather_code: Int?
            }
            struct Daily: Decodable {
                let snowfall_sum: [Double?]?
                let temperature_2m_max: [Double?]?
                let temperature_2m_min: [Double?]?
                let precipitation_probability_max: [Double?]?
            }
            struct Hourly: Decodable {
                let freezing_level_height: [Double?]?
            }
            let current: Current?
            let daily: Daily?
            let hourly: Hourly?
        }

        let decoded = try JSONDecoder().decode(Response.self, from: data)
        let code = decoded.current?.weather_code ?? 0
        let snowSums = (decoded.daily?.snowfall_sum ?? []).compactMap { $0 }
        let snow24 = snowSums.first ?? 0
        let snow72 = snowSums.prefix(3).reduce(0, +)
        let freezingMeters = decoded.hourly?.freezing_level_height?.compactMap { $0 }.first
        let freezingFeet = freezingMeters.map { $0 * 3.28084 }

        return OpenMeteoForecast(
            currentTempF: decoded.current?.temperature_2m,
            windSpeedMPH: decoded.current?.wind_speed_10m,
            currentSnowfallInches: decoded.current?.snowfall ?? 0,
            weatherCode: code,
            weatherSummary: OpenMeteoForecast.describeWMO(code),
            snowfallNext24hInches: snow24,
            snowfallNext72hInches: snow72,
            highTempF: decoded.daily?.temperature_2m_max?.compactMap { $0 }.first,
            lowTempF: decoded.daily?.temperature_2m_min?.compactMap { $0 }.first,
            precipChancePercent: decoded.daily?.precipitation_probability_max?.compactMap { $0 }.first,
            freezingLevelFeet: freezingFeet,
            fetchedAt: now
        )
    }

    // MARK: - NWS (US)

    public static func fetchNWS(
        latitude: Double,
        longitude: Double,
        session: URLSession = .shared,
        now: Date = Date()
    ) async throws -> NWSForecast {
        struct PointsResp: Decodable {
            struct Props: Decodable {
                let forecastGridData: String?
            }
            let properties: Props
        }
        let lat = String(format: "%.4f", latitude)
        let lon = String(format: "%.4f", longitude)
        guard let pointsURL = URL(string: "https://api.weather.gov/points/\(lat),\(lon)") else {
            throw URLError(.badURL)
        }
        var pReq = URLRequest(url: pointsURL)
        pReq.timeoutInterval = 10
        pReq.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        pReq.setValue("application/geo+json", forHTTPHeaderField: "Accept")
        let (pData, _) = try await session.data(for: pReq)
        let points = try JSONDecoder().decode(PointsResp.self, from: pData)
        guard let gridStr = points.properties.forecastGridData, let gridURL = URL(string: gridStr) else {
            throw NSError(domain: "MorningCheckFeeds", code: 1, userInfo: [NSLocalizedDescriptionKey: "No NWS grid URL"])
        }
        var gReq = URLRequest(url: gridURL)
        gReq.timeoutInterval = 12
        gReq.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        gReq.setValue("application/geo+json", forHTTPHeaderField: "Accept")
        let (gData, _) = try await session.data(for: gReq)
        return try parseNWS(data: gData, now: now)
    }

    public static func fetchNWS(session: URLSession = .shared, now: Date = Date()) async throws -> NWSForecast {
        var req = URLRequest(url: nwsURL)
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("application/geo+json", forHTTPHeaderField: "Accept")
        let (data, _) = try await session.data(for: req)
        return try parseNWS(data: data, now: now)
    }

    // MARK: - Regional Adapters (SNOTEL, NWAC, WSDOT)

    public static func fetchSNOTEL(
        stationTriplet: String = "791:WA:SNTL",
        session: URLSession = .shared,
        now: Date = Date()
    ) async throws -> SNOTELReport {
        let (data, _) = try await session.data(from: snotelURL(stationTriplet: stationTriplet, endingOn: now))
        return try parseSNOTEL(data: data)
    }

    public static func fetchNWAC(
        zoneID: Int = 3024,
        fallbackZoneName: String = "Stevens Pass",
        fallbackSlug: String = "stevens-pass",
        session: URLSession = .shared
    ) async throws -> NWACForecast {
        guard let url = URL(string: "https://api.avalanche.org/v2/public/product?type=forecast&center_id=NWAC&zone_id=\(zoneID)") else {
            throw URLError(.badURL)
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 12
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let (data, _) = try await session.data(for: req)
        return try parseNWAC(data: data, fallbackZoneName: fallbackZoneName, fallbackSlug: fallbackSlug)
    }

    public static func fetchWSDOT(
        passKeyword: String = "Stevens",
        cameraKeyword: String = "Stevens Pass",
        session: URLSession = .shared
    ) async throws -> WSDOTPassReport {
        let passWhere = "PassName LIKE '%\(passKeyword)%'"
            .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let camWhere = "CameraTitle LIKE '%\(cameraKeyword)%'"
            .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        guard let passURL = URL(string: "https://data.wsdot.wa.gov/arcgis/rest/services/TravelInformation/TravelInfoMtPassReports/FeatureServer/0/query?where=\(passWhere)&outFields=*&f=json"),
              let camURL = URL(string: "https://data.wsdot.wa.gov/arcgis/rest/services/TravelInformation/TravelInfoCamerasWeather/FeatureServer/0/query?where=\(camWhere)&outFields=*&f=json") else {
            throw URLError(.badURL)
        }
        async let passData = session.data(from: passURL).0
        async let camData = session.data(from: camURL).0
        return try parseWSDOT(passData: await passData, cameraData: await camData, cameraKeyword: cameraKeyword)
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

    public static func parseNWAC(
        data: Data,
        fallbackZoneName: String = "Stevens Pass",
        fallbackSlug: String = "stevens-pass"
    ) throws -> NWACForecast {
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
        let url = zone?.url.flatMap(URL.init(string:)) ?? URL(string: "https://nwac.us/forecasts/avalanche/\(fallbackSlug)")!
        let cleanBottom = stripHTML(decoded.bottom_line ?? "")

        return NWACForecast(
            zoneName: zone?.name ?? fallbackZoneName,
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

    public static func parseWSDOT(
        passData: Data,
        cameraData: Data,
        cameraKeyword: String = "Stevens Pass"
    ) throws -> WSDOTPassReport {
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
            throw NSError(domain: "MorningCheckFeeds", code: 3, userInfo: [NSLocalizedDescriptionKey: "No WSDOT pass record"])
        }

        let camsDecoded = try? JSONDecoder().decode(CamResp.self, from: cameraData)
        let cameras: [WSDOTCamera] = (camsDecoded?.features ?? []).compactMap { f in
            guard let title = f.attributes.CameraTitle,
                  title.localizedCaseInsensitiveContains(cameraKeyword),
                  let urlStr = f.attributes.ImageURL,
                  let url = URL(string: urlStr) else { return nil }
            return WSDOTCamera(id: f.attributes.OBJECTID, title: title, imageURL: url, direction: f.attributes.CompassDirection)
        }

        return WSDOTPassReport(
            passName: attr.PassName ?? cameraKeyword,
            elevationFeet: attr.Elevation ?? 4061,
            weather: (attr.Weather ?? "Unknown").trimmingCharacters(in: .whitespacesAndNewlines),
            roadCondition: (attr.RoadCondition ?? "Unknown").trimmingCharacters(in: .whitespacesAndNewlines),
            eastboundAdvisory: (attr.PublicMessage1 ?? "No restrictions").trimmingCharacters(in: .whitespacesAndNewlines),
            westboundAdvisory: (attr.PublicMessage2 ?? "No restrictions").trimmingCharacters(in: .whitespacesAndNewlines),
            cameras: cameras
        )
    }
}

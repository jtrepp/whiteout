import Foundation

public struct ResortWebcam: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var imageURL: URL?
    public var pageURL: URL
    public var source: String

    public init(id: String, title: String, imageURL: URL? = nil, pageURL: URL, source: String) {
        self.id = id
        self.title = title
        self.imageURL = imageURL
        self.pageURL = pageURL
        self.source = source
    }
}

public struct RegionalAdapterConfig: Codable, Equatable, Hashable, Sendable {
    public var nwacZoneID: Int?
    public var nwacZoneName: String?
    public var nwacWebSlug: String?
    public var snotelStationTriplet: String?
    public var snotelStationName: String?
    public var wsdotPassKeyword: String?
    public var wsdotCameraKeyword: String?
    public var wsdotLabel: String?

    public init(
        nwacZoneID: Int? = nil,
        nwacZoneName: String? = nil,
        nwacWebSlug: String? = nil,
        snotelStationTriplet: String? = nil,
        snotelStationName: String? = nil,
        wsdotPassKeyword: String? = nil,
        wsdotCameraKeyword: String? = nil,
        wsdotLabel: String? = nil
    ) {
        self.nwacZoneID = nwacZoneID
        self.nwacZoneName = nwacZoneName
        self.nwacWebSlug = nwacWebSlug
        self.snotelStationTriplet = snotelStationTriplet
        self.snotelStationName = snotelStationName
        self.wsdotPassKeyword = wsdotPassKeyword
        self.wsdotCameraKeyword = wsdotCameraKeyword
        self.wsdotLabel = wsdotLabel
    }
}

public struct SkiResort: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var region: String
    public var country: String
    public var latitude: Double
    public var longitude: Double
    public var baseElevationFeet: Int
    public var summitElevationFeet: Int
    /// [minLon, minLat, maxLon, maxLat]
    public var bbox: [Double]
    public var mtnPowderID: Int?
    public var liftieSlug: String?
    public var regionalAdapter: RegionalAdapterConfig?
    public var webcams: [ResortWebcam]
    public var isBundledOffline: Bool

    public var coordinate: SkiCoordinate {
        SkiCoordinate(latitude: latitude, longitude: longitude)
    }

    public var verticalDropFeet: Int {
        max(0, summitElevationFeet - baseElevationFeet)
    }

    public init(
        id: String,
        name: String,
        region: String,
        country: String,
        latitude: Double,
        longitude: Double,
        baseElevationFeet: Int,
        summitElevationFeet: Int,
        bbox: [Double],
        mtnPowderID: Int? = nil,
        liftieSlug: String? = nil,
        regionalAdapter: RegionalAdapterConfig? = nil,
        webcams: [ResortWebcam] = [],
        isBundledOffline: Bool = false
    ) {
        self.id = id
        self.name = name
        self.region = region
        self.country = country
        self.latitude = latitude
        self.longitude = longitude
        self.baseElevationFeet = baseElevationFeet
        self.summitElevationFeet = summitElevationFeet
        self.bbox = bbox
        self.mtnPowderID = mtnPowderID
        self.liftieSlug = liftieSlug
        self.regionalAdapter = regionalAdapter
        self.webcams = webcams
        self.isBundledOffline = isBundledOffline
    }
}

public enum SkiResortCatalog {
    public static let defaultResortID = "stevens-pass"

    public static let all: [SkiResort] = [
        // MARK: Pacific Northwest
        SkiResort(
            id: "stevens-pass",
            name: "Stevens Pass",
            region: "Washington",
            country: "US",
            latitude: 47.7448,
            longitude: -121.0890,
            baseElevationFeet: 4061,
            summitElevationFeet: 5845,
            bbox: [-121.135, 47.720, -121.045, 47.768],
            liftieSlug: "stevens",
            regionalAdapter: RegionalAdapterConfig(
                nwacZoneID: 3024,
                nwacZoneName: "Stevens Pass",
                nwacWebSlug: "stevens-pass",
                snotelStationTriplet: "791:WA:SNTL",
                snotelStationName: "Stevens Pass SNOTEL #791",
                wsdotPassKeyword: "Stevens",
                wsdotCameraKeyword: "Stevens Pass",
                wsdotLabel: "US-2 · WSDOT"
            ),
            webcams: [
                ResortWebcam(
                    id: "stevens-base",
                    title: "Stevens Pass Base & Summit Cams",
                    pageURL: URL(string: "https://www.stevenspass.com/the-mountain/mountain-conditions/mountain-cams.aspx")!,
                    source: "Stevens Pass"
                ),
                ResortWebcam(
                    id: "stevens-snowstake",
                    title: "Stevens Pass Snow Stake",
                    pageURL: URL(string: "https://www.stevenspass.com/the-mountain/mountain-conditions/snow-and-weather-report.aspx")!,
                    source: "Stevens Pass"
                )
            ],
            isBundledOffline: true
        ),
        SkiResort(
            id: "crystal-mountain",
            name: "Crystal Mountain",
            region: "Washington",
            country: "US",
            latitude: 46.9355,
            longitude: -121.4745,
            baseElevationFeet: 4400,
            summitElevationFeet: 7012,
            bbox: [-121.525, 46.905, -121.430, 46.960],
            mtnPowderID: 80,
            liftieSlug: "crystal-mountain",
            regionalAdapter: RegionalAdapterConfig(
                nwacZoneID: 3026,
                nwacZoneName: "West Slopes South",
                nwacWebSlug: "west-slopes-south",
                snotelStationTriplet: "642:WA:SNTL",
                snotelStationName: "Morse Lake SNOTEL #642",
                wsdotPassKeyword: "Cayuse",
                wsdotCameraKeyword: "SR 410",
                wsdotLabel: "SR-410 · WSDOT"
            ),
            webcams: [
                ResortWebcam(
                    id: "crystal-summit",
                    title: "Summit House & Rainier Cam",
                    pageURL: URL(string: "https://www.crystalmountainresort.com/the-mountain/mountain-report-and-webcams/webcams")!,
                    source: "Crystal Mountain"
                ),
                ResortWebcam(
                    id: "crystal-green-valley",
                    title: "Green Valley & Base Cams",
                    pageURL: URL(string: "https://www.crystalmountainresort.com/the-mountain/mountain-report-and-webcams/webcams")!,
                    source: "Crystal Mountain"
                )
            ]
        ),
        SkiResort(
            id: "snoqualmie-pass",
            name: "The Summit at Snoqualmie",
            region: "Washington",
            country: "US",
            latitude: 47.4204,
            longitude: -121.4138,
            baseElevationFeet: 2610,
            summitElevationFeet: 5420,
            bbox: [-121.455, 47.385, -121.375, 47.460],
            liftieSlug: "alpental",
            regionalAdapter: RegionalAdapterConfig(
                nwacZoneID: 3025,
                nwacZoneName: "Snoqualmie Pass",
                nwacWebSlug: "snoqualmie-pass",
                snotelStationTriplet: "672:WA:SNTL",
                snotelStationName: "Olallie Meadows SNOTEL #672",
                wsdotPassKeyword: "Snoqualmie",
                wsdotCameraKeyword: "Snoqualmie Pass",
                wsdotLabel: "I-90 · WSDOT"
            ),
            webcams: [
                ResortWebcam(
                    id: "snoqualmie-cams",
                    title: "Alpental & Summit West Cams",
                    pageURL: URL(string: "https://www.summitatsnoqualmie.com/webcams")!,
                    source: "Summit at Snoqualmie"
                )
            ]
        ),
        SkiResort(
            id: "mt-baker",
            name: "Mt. Baker",
            region: "Washington",
            country: "US",
            latitude: 48.8570,
            longitude: -121.6695,
            baseElevationFeet: 3500,
            summitElevationFeet: 5089,
            bbox: [-121.705, 48.835, -121.635, 48.875],
            liftieSlug: "mt-baker",
            regionalAdapter: RegionalAdapterConfig(
                nwacZoneID: 3022,
                nwacZoneName: "West Slopes North",
                nwacWebSlug: "west-slopes-north",
                snotelStationTriplet: "909:WA:SNTL",
                snotelStationName: "Wells Creek SNOTEL #909",
                wsdotPassKeyword: "Mt. Baker",
                wsdotCameraKeyword: "SR 542",
                wsdotLabel: "SR-542 · WSDOT"
            ),
            webcams: [
                ResortWebcam(
                    id: "baker-cams",
                    title: "Heather Meadows & White Salmon Cams",
                    pageURL: URL(string: "https://www.mtbaker.us/snow-report/")!,
                    source: "Mt. Baker"
                )
            ]
        ),
        SkiResort(
            id: "mt-hood-meadows",
            name: "Mt. Hood Meadows",
            region: "Oregon",
            country: "US",
            latitude: 45.3318,
            longitude: -121.6652,
            baseElevationFeet: 4523,
            summitElevationFeet: 7300,
            bbox: [-121.705, 45.310, -121.625, 45.360],
            liftieSlug: "hood-meadows",
            regionalAdapter: RegionalAdapterConfig(
                nwacZoneID: 3027,
                nwacZoneName: "Mt. Hood",
                nwacWebSlug: "mt-hood",
                snotelStationTriplet: "651:OR:SNTL",
                snotelStationName: "Mt. Hood Test Site SNOTEL #651"
            ),
            webcams: [
                ResortWebcam(
                    id: "meadows-cams",
                    title: "Mt. Hood Meadows Live Cams",
                    pageURL: URL(string: "https://www.skihood.com/the-mountain/conditions")!,
                    source: "Mt. Hood Meadows"
                )
            ]
        ),
        SkiResort(
            id: "mt-bachelor",
            name: "Mt. Bachelor",
            region: "Oregon",
            country: "US",
            latitude: 43.9792,
            longitude: -121.6886,
            baseElevationFeet: 5700,
            summitElevationFeet: 9065,
            bbox: [-121.735, 43.950, -121.640, 44.015],
            liftieSlug: "mt-bachelor",
            webcams: [
                ResortWebcam(
                    id: "bachelor-cams",
                    title: "Pine Marten & Summit Cams",
                    pageURL: URL(string: "https://www.mtbachelor.com/the-mountain/webcams")!,
                    source: "Mt. Bachelor"
                )
            ]
        ),
        SkiResort(
            id: "whistler-blackcomb",
            name: "Whistler Blackcomb",
            region: "British Columbia",
            country: "CA",
            latitude: 50.1163,
            longitude: -122.9574,
            baseElevationFeet: 2214,
            summitElevationFeet: 7494,
            bbox: [-123.020, 50.045, -122.860, 50.145],
            liftieSlug: "whistler-blackcomb",
            webcams: [
                ResortWebcam(
                    id: "whistler-cams",
                    title: "Peak 2 Peak & Roundhouse Cams",
                    pageURL: URL(string: "https://www.whistlerblackcomb.com/the-mountain/mountain-conditions/mountain-cams.aspx")!,
                    source: "Whistler Blackcomb"
                )
            ]
        ),

        // MARK: California & Tahoe
        SkiResort(
            id: "palisades-tahoe",
            name: "Palisades Tahoe",
            region: "California",
            country: "US",
            latitude: 39.1970,
            longitude: -120.2357,
            baseElevationFeet: 6200,
            summitElevationFeet: 9050,
            bbox: [-120.295, 39.140, -120.195, 39.225],
            mtnPowderID: 61,
            liftieSlug: "palisades",
            webcams: [
                ResortWebcam(
                    id: "palisades-cams",
                    title: "KT-22, High Camp & Alpine Cams",
                    pageURL: URL(string: "https://www.palisadestahoe.com/mountain-information/webcams")!,
                    source: "Palisades Tahoe"
                )
            ]
        ),
        SkiResort(
            id: "mammoth-mountain",
            name: "Mammoth Mountain",
            region: "California",
            country: "US",
            latitude: 37.6308,
            longitude: -119.0326,
            baseElevationFeet: 7953,
            summitElevationFeet: 11053,
            bbox: [-119.075, 37.610, -118.985, 37.665],
            mtnPowderID: 60,
            liftieSlug: "mammoth-lakes",
            webcams: [
                ResortWebcam(
                    id: "mammoth-cams",
                    title: "Main Lodge, McCoy & Summit Cams",
                    pageURL: URL(string: "https://www.mammothmountain.com/on-the-mountain/mammoth-webcam")!,
                    source: "Mammoth Mountain"
                )
            ]
        ),
        SkiResort(
            id: "heavenly",
            name: "Heavenly",
            region: "California / Nevada",
            country: "US",
            latitude: 38.9353,
            longitude: -119.9400,
            baseElevationFeet: 6540,
            summitElevationFeet: 10067,
            bbox: [-119.970, 38.900, -119.875, 38.965],
            liftieSlug: "heavenly",
            webcams: [
                ResortWebcam(
                    id: "heavenly-cams",
                    title: "Gondola Top & Lake View Cams",
                    pageURL: URL(string: "https://www.skiheavenly.com/the-mountain/mountain-conditions/mountain-cams.aspx")!,
                    source: "Heavenly"
                )
            ]
        ),

        // MARK: Rockies (CO, UT, WY, MT, ID)
        SkiResort(
            id: "vail",
            name: "Vail",
            region: "Colorado",
            country: "US",
            latitude: 39.6061,
            longitude: -106.3550,
            baseElevationFeet: 8120,
            summitElevationFeet: 11570,
            bbox: [-106.420, 39.575, -106.290, 39.650],
            liftieSlug: "vail",
            webcams: [
                ResortWebcam(
                    id: "vail-cams",
                    title: "Mid-Vail & Back Bowls Cams",
                    pageURL: URL(string: "https://www.vail.com/the-mountain/mountain-conditions/mountain-cams.aspx")!,
                    source: "Vail"
                )
            ]
        ),
        SkiResort(
            id: "breckenridge",
            name: "Breckenridge",
            region: "Colorado",
            country: "US",
            latitude: 39.4802,
            longitude: -106.0667,
            baseElevationFeet: 9600,
            summitElevationFeet: 12998,
            bbox: [-106.115, 39.450, -106.040, 39.520],
            liftieSlug: "breck",
            webcams: [
                ResortWebcam(
                    id: "breck-cams",
                    title: "Peak 8 & Imperial Express Cams",
                    pageURL: URL(string: "https://www.breckenridge.com/the-mountain/mountain-conditions/mountain-cams.aspx")!,
                    source: "Breckenridge"
                )
            ]
        ),
        SkiResort(
            id: "winter-park",
            name: "Winter Park",
            region: "Colorado",
            country: "US",
            latitude: 39.8868,
            longitude: -105.7625,
            baseElevationFeet: 9000,
            summitElevationFeet: 12060,
            bbox: [-105.805, 39.845, -105.735, 39.905],
            mtnPowderID: 5,
            liftieSlug: "winter-park",
            webcams: [
                ResortWebcam(
                    id: "winter-park-cams",
                    title: "Mary Jane & Sunspot Cams",
                    pageURL: URL(string: "https://www.winterparkresort.com/the-mountain/mountain-cams")!,
                    source: "Winter Park"
                )
            ]
        ),
        SkiResort(
            id: "steamboat",
            name: "Steamboat",
            region: "Colorado",
            country: "US",
            latitude: 40.4572,
            longitude: -106.8045,
            baseElevationFeet: 6900,
            summitElevationFeet: 10568,
            bbox: [-106.825, 40.435, -106.735, 40.485],
            mtnPowderID: 6,
            liftieSlug: "steamboat",
            webcams: [
                ResortWebcam(
                    id: "steamboat-cams",
                    title: "Thunderhead & Champagne Powder Cams",
                    pageURL: URL(string: "https://www.steamboat.com/the-mountain/live-cams")!,
                    source: "Steamboat"
                )
            ]
        ),
        SkiResort(
            id: "park-city",
            name: "Park City Mountain",
            region: "Utah",
            country: "US",
            latitude: 40.6514,
            longitude: -111.5080,
            baseElevationFeet: 6800,
            summitElevationFeet: 10026,
            bbox: [-111.595, 40.615, -111.490, 40.705],
            liftieSlug: "parkcity",
            webcams: [
                ResortWebcam(
                    id: "parkcity-cams",
                    title: "Jupiter, Crescent & Canyons Cams",
                    pageURL: URL(string: "https://www.parkcitymountain.com/the-mountain/mountain-conditions/mountain-cams.aspx")!,
                    source: "Park City"
                )
            ]
        ),
        SkiResort(
            id: "snowbird",
            name: "Snowbird",
            region: "Utah",
            country: "US",
            latitude: 40.5829,
            longitude: -111.6556,
            baseElevationFeet: 7760,
            summitElevationFeet: 11000,
            bbox: [-111.690, 40.545, -111.625, 40.595],
            liftieSlug: "snowbird",
            webcams: [
                ResortWebcam(
                    id: "snowbird-cams",
                    title: "Hidden Peak Tram & Snow Stake Cams",
                    pageURL: URL(string: "https://www.snowbird.com/mountain-report/")!,
                    source: "Snowbird"
                )
            ]
        ),
        SkiResort(
            id: "solitude",
            name: "Solitude Mountain",
            region: "Utah",
            country: "US",
            latitude: 40.6199,
            longitude: -111.5919,
            baseElevationFeet: 7994,
            summitElevationFeet: 10488,
            bbox: [-111.620, 40.595, -111.570, 40.635],
            mtnPowderID: 65,
            liftieSlug: "solitude",
            webcams: [
                ResortWebcam(
                    id: "solitude-cams",
                    title: "Moonbeam & Summit Cams",
                    pageURL: URL(string: "https://www.solitudemountain.com/mountain-and-village/conditions-and-maps")!,
                    source: "Solitude"
                )
            ]
        ),
        SkiResort(
            id: "jackson-hole",
            name: "Jackson Hole",
            region: "Wyoming",
            country: "US",
            latitude: 43.5828,
            longitude: -110.8220,
            baseElevationFeet: 6311,
            summitElevationFeet: 10450,
            bbox: [-110.895, 43.570, -110.815, 43.620],
            liftieSlug: "jackson-hole",
            webcams: [
                ResortWebcam(
                    id: "jh-cams",
                    title: "Rendezvous Peak & Corbet's Cams",
                    pageURL: URL(string: "https://www.jacksonhole.com/live-mountain-cams")!,
                    source: "Jackson Hole"
                )
            ]
        ),
        SkiResort(
            id: "big-sky",
            name: "Big Sky Resort",
            region: "Montana",
            country: "US",
            latitude: 45.2857,
            longitude: -111.4012,
            baseElevationFeet: 7500,
            summitElevationFeet: 11166,
            bbox: [-111.475, 45.245, -111.365, 45.315],
            liftieSlug: "big-sky",
            webcams: [
                ResortWebcam(
                    id: "big-sky-cams",
                    title: "Lone Peak Tram & Base Cams",
                    pageURL: URL(string: "https://bigskyresort.com/webcams")!,
                    source: "Big Sky"
                )
            ]
        ),
        SkiResort(
            id: "sun-valley",
            name: "Sun Valley",
            region: "Idaho",
            country: "US",
            latitude: 43.6584,
            longitude: -114.4092,
            baseElevationFeet: 5750,
            summitElevationFeet: 9150,
            bbox: [-114.455, 43.625, -114.375, 43.685],
            liftieSlug: "sunvalley",
            webcams: [
                ResortWebcam(
                    id: "sun-valley-cams",
                    title: "Bald Mountain & River Run Cams",
                    pageURL: URL(string: "https://www.sunvalley.com/mountain-info/webcams")!,
                    source: "Sun Valley"
                )
            ]
        ),

        // MARK: East Coast & International
        SkiResort(
            id: "stowe",
            name: "Stowe",
            region: "Vermont",
            country: "US",
            latitude: 44.5303,
            longitude: -72.7814,
            baseElevationFeet: 1559,
            summitElevationFeet: 3719,
            bbox: [-72.825, 44.510, -72.765, 44.555],
            liftieSlug: "stowe",
            webcams: [
                ResortWebcam(
                    id: "stowe-cams",
                    title: "Mansfield Gondola & Spruce Cams",
                    pageURL: URL(string: "https://www.stowe.com/the-mountain/mountain-conditions/mountain-cams.aspx")!,
                    source: "Stowe"
                )
            ]
        ),
        SkiResort(
            id: "sugarbush",
            name: "Sugarbush",
            region: "Vermont",
            country: "US",
            latitude: 44.1359,
            longitude: -72.9029,
            baseElevationFeet: 1483,
            summitElevationFeet: 4083,
            bbox: [-72.950, 44.115, -72.885, 44.185],
            mtnPowderID: 70,
            liftieSlug: "sugarbush",
            webcams: [
                ResortWebcam(
                    id: "sugarbush-cams",
                    title: "Lincoln Peak & Mt. Ellen Cams",
                    pageURL: URL(string: "https://www.sugarbush.com/mountain/webcams")!,
                    source: "Sugarbush"
                )
            ]
        ),
        SkiResort(
            id: "stratton",
            name: "Stratton",
            region: "Vermont",
            country: "US",
            latitude: 43.1134,
            longitude: -72.9081,
            baseElevationFeet: 1872,
            summitElevationFeet: 3875,
            bbox: [-72.945, 43.095, -72.890, 43.135],
            mtnPowderID: 1,
            liftieSlug: "stratton",
            webcams: [
                ResortWebcam(
                    id: "stratton-cams",
                    title: "Summit Gondola & Base Cams",
                    pageURL: URL(string: "https://www.stratton.com/the-mountain/webcams")!,
                    source: "Stratton"
                )
            ]
        ),
        SkiResort(
            id: "tremblant",
            name: "Mont-Tremblant",
            region: "Quebec",
            country: "CA",
            latitude: 46.2094,
            longitude: -74.5855,
            baseElevationFeet: 870,
            summitElevationFeet: 2871,
            bbox: [-74.615, 46.190, -74.545, 46.245],
            mtnPowderID: 4,
            liftieSlug: "tremblant",
            webcams: [
                ResortWebcam(
                    id: "tremblant-cams",
                    title: "Summit & Pedestrian Village Cams",
                    pageURL: URL(string: "https://www.tremblant.ca/mountain-village/webcams")!,
                    source: "Mont-Tremblant"
                )
            ]
        ),
        SkiResort(
            id: "zermatt",
            name: "Zermatt",
            region: "Valais",
            country: "CH",
            latitude: 46.0207,
            longitude: 7.7491,
            baseElevationFeet: 5315,
            summitElevationFeet: 12740,
            bbox: [7.680, 45.930, 7.825, 46.040],
            webcams: [
                ResortWebcam(
                    id: "zermatt-cams",
                    title: "Matterhorn Glacier Paradise Cams",
                    pageURL: URL(string: "https://www.zermatt.ch/en/Webcams")!,
                    source: "Zermatt"
                )
            ]
        ),
        SkiResort(
            id: "chamonix",
            name: "Chamonix Mont-Blanc",
            region: "Haute-Savoie",
            country: "FR",
            latitude: 45.9237,
            longitude: 6.8694,
            baseElevationFeet: 3395,
            summitElevationFeet: 12605,
            bbox: [6.810, 45.875, 6.975, 46.010],
            webcams: [
                ResortWebcam(
                    id: "chamonix-cams",
                    title: "Aiguille du Midi & Brevent Cams",
                    pageURL: URL(string: "https://www.chamonix.com/webcams")!,
                    source: "Chamonix"
                )
            ]
        )
    ]

    public static var defaultResort: SkiResort {
        resort(id: defaultResortID) ?? all[0]
    }

    public static func resort(id: String) -> SkiResort? {
        all.first { $0.id == id }
    }

    /// Returns the closest resort within maxDistanceKM, or nil if no catalog resort is nearby.
    public static func nearestResort(
        to coordinate: SkiCoordinate,
        maxDistanceKM: Double = 45.0,
        resorts: [SkiResort] = all
    ) -> (resort: SkiResort, distanceKM: Double)? {
        var best: (SkiResort, Double)?
        for resort in resorts {
            let km = SkiMapMatcher.distanceMeters(coordinate, resort.coordinate) / 1000.0
            if km <= maxDistanceKM, best == nil || km < best!.1 {
                best = (resort, km)
            }
        }
        return best
    }

    public static func search(_ query: String, resorts: [SkiResort] = all) -> [SkiResort] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return resorts }
        return resorts.filter {
            $0.name.localizedCaseInsensitiveContains(trimmed)
                || $0.region.localizedCaseInsensitiveContains(trimmed)
                || $0.country.localizedCaseInsensitiveContains(trimmed)
        }
    }
}

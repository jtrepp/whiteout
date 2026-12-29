import Foundation

public enum LiftOperationalStatus: String, Codable, Equatable, Sendable, CaseIterable {
    case open
    case closed
    case hold
    case scheduled
    case unknown

    public var displayLabel: String {
        switch self {
        case .open: return "Open"
        case .closed: return "Closed"
        case .hold: return "On Hold"
        case .scheduled: return "Scheduled"
        case .unknown: return "Unknown"
        }
    }

    public static func from(raw: String) -> LiftOperationalStatus {
        let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lower.contains("open") { return .open }
        if lower.contains("hold") || lower.contains("delay") || lower.contains("wind") { return .hold }
        if lower.contains("schedule") || lower.contains("expect") { return .scheduled }
        if lower.contains("close") { return .closed }
        return .unknown
    }
}

public enum LiftWaitSource: String, Codable, Equatable, Sendable {
    case official
    case observedSession
    case none
}

public struct LiftStatusInfo: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var normalizedName: String
    public var status: LiftOperationalStatus
    public var waitMinutes: Int?
    public var waitSource: LiftWaitSource
    public var liftType: String?
    public var updatedAt: String?

    public init(
        id: String,
        name: String,
        status: LiftOperationalStatus,
        waitMinutes: Int? = nil,
        waitSource: LiftWaitSource = .none,
        liftType: String? = nil,
        updatedAt: String? = nil
    ) {
        self.id = id
        self.name = name
        self.normalizedName = LiftStatusService.normalize(name)
        self.status = status
        self.waitMinutes = waitMinutes
        self.waitSource = waitSource
        self.liftType = liftType
        self.updatedAt = updatedAt
    }
}

public struct LiftStatusSnapshot: Codable, Equatable, Sendable {
    public var resortID: String
    public var source: String
    public var fetchedAt: Date
    public var lifts: [LiftStatusInfo]

    public var openCount: Int { lifts.filter { $0.status == .open }.count }
    public var holdCount: Int { lifts.filter { $0.status == .hold }.count }
    public var closedCount: Int { lifts.filter { $0.status == .closed }.count }
    public var scheduledCount: Int { lifts.filter { $0.status == .scheduled }.count }

    public init(resortID: String, source: String, fetchedAt: Date = Date(), lifts: [LiftStatusInfo]) {
        self.resortID = resortID
        self.source = source
        self.fetchedAt = fetchedAt
        self.lifts = lifts
    }
}

public enum LiftStatusService {
    public static let userAgent = "Whiteout/1.0 (https://github.com/jtrepp/whiteout)"

    public static func normalize(_ name: String) -> String {
        let lower = name.lowercased()
        let stripped = lower
            .replacingOccurrences(of: "express", with: "")
            .replacingOccurrences(of: "chairlift", with: "")
            .replacingOccurrences(of: "chair", with: "")
            .replacingOccurrences(of: "gondola", with: "")
            .replacingOccurrences(of: "quad", with: "")
            .replacingOccurrences(of: "triple", with: "")
            .replacingOccurrences(of: "double", with: "")
            .replacingOccurrences(of: "lift", with: "")
        let scalars = stripped.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || $0 == " " }
        return String(String.UnicodeScalarView(scalars))
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    /// Matches an OSM lift feature name to a live status entry using exact or token overlap.
    public static func match(featureName: String, in snapshot: LiftStatusSnapshot?) -> LiftStatusInfo? {
        guard let snapshot, !snapshot.lifts.isEmpty else { return nil }
        let target = normalize(featureName)
        guard !target.isEmpty else { return nil }
        if let exact = snapshot.lifts.first(where: { $0.normalizedName == target }) {
            return exact
        }
        if let contains = snapshot.lifts.first(where: {
            !$0.normalizedName.isEmpty && ($0.normalizedName.contains(target) || target.contains($0.normalizedName))
        }) {
            return contains
        }
        let targetTokens = Set(target.split(separator: " "))
        guard !targetTokens.isEmpty else { return nil }
        var best: (LiftStatusInfo, Double)?
        for lift in snapshot.lifts {
            let tokens = Set(lift.normalizedName.split(separator: " "))
            let overlap = Double(targetTokens.intersection(tokens).count)
            let denom = Double(max(targetTokens.count, tokens.count))
            guard denom > 0 else { continue }
            let ratio = overlap / denom
            if ratio >= 0.5, best == nil || ratio > best!.1 {
                best = (lift, ratio)
            }
        }
        return best?.0
    }

    /// Fetches live lift status for a resort, preferring verified MtnPowder feeds and falling back to Liftie.
    public static func fetch(
        for resort: SkiResort,
        session: URLSession = .shared,
        now: Date = Date()
    ) async -> LiftStatusSnapshot? {
        if let mtnID = resort.mtnPowderID,
           let url = URL(string: "https://mtnpowder.com/feed?resortId=\(mtnID)") {
            var req = URLRequest(url: url)
            req.timeoutInterval = 12
            req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            if let (data, resp) = try? await session.data(for: req),
               let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
               let parsed = try? parseMtnPowder(data: data, resortID: resort.id, now: now),
               !parsed.lifts.isEmpty {
                return parsed
            }
        }

        if let slug = resort.liftieSlug,
           let url = URL(string: "https://liftie.info/api/resort/\(slug)") {
            var req = URLRequest(url: url)
            req.timeoutInterval = 10
            req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            if let (data, resp) = try? await session.data(for: req),
               let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
               let parsed = try? parseLiftie(data: data, resortID: resort.id, now: now),
               !parsed.lifts.isEmpty {
                return parsed
            }
        }

        return nil
    }

    public static func parseMtnPowder(
        data: Data,
        resortID: String,
        now: Date = Date()
    ) throws -> LiftStatusSnapshot {
        struct Feed: Decodable {
            struct Area: Decodable {
                let Name: String?
                let Lifts: [Lift]?
            }
            struct Lift: Decodable {
                let Id: Int?
                let Name: String
                let Status: String?
                let StatusEnglish: String?
                let LiftType: String?
                let UpdateDate: String?
                let WaitTime: String?
                let WaitTimeString: String?
            }
            let Name: String?
            let MountainAreas: [Area]?
        }

        let feed = try JSONDecoder().decode(Feed.self, from: data)
        var seen = Set<String>()
        var items: [LiftStatusInfo] = []

        for area in feed.MountainAreas ?? [] {
            for lift in area.Lifts ?? [] {
                let key = lift.Name.lowercased()
                guard !seen.contains(key) else { continue }
                seen.insert(key)

                let rawStatus = lift.StatusEnglish ?? lift.Status ?? "unknown"
                let status = LiftOperationalStatus.from(raw: rawStatus)
                let wait = parseWaitMinutes(lift.WaitTime) ?? parseWaitMinutes(lift.WaitTimeString)
                items.append(LiftStatusInfo(
                    id: lift.Id.map { "mp-\($0)" } ?? "mp-\(key)",
                    name: lift.Name,
                    status: status,
                    waitMinutes: wait,
                    waitSource: wait != nil ? .official : .none,
                    liftType: lift.LiftType,
                    updatedAt: lift.UpdateDate
                ))
            }
        }

        return LiftStatusSnapshot(
            resortID: resortID,
            source: "MtnPowder",
            fetchedAt: now,
            lifts: items
        )
    }

    public static func parseLiftie(
        data: Data,
        resortID: String,
        now: Date = Date()
    ) throws -> LiftStatusSnapshot {
        struct LiftieResponse: Decodable {
            struct Lifts: Decodable {
                let status: [String: String]?
            }
            let lifts: Lifts?
        }

        let decoded = try JSONDecoder().decode(LiftieResponse.self, from: data)
        let statusMap = decoded.lifts?.status ?? [:]
        let items = statusMap.keys.sorted().map { name in
            LiftStatusInfo(
                id: "liftie-\(name.lowercased())",
                name: name,
                status: LiftOperationalStatus.from(raw: statusMap[name] ?? "unknown"),
                waitMinutes: nil,
                waitSource: .none
            )
        }
        return LiftStatusSnapshot(
            resortID: resortID,
            source: "Liftie",
            fetchedAt: now,
            lifts: items
        )
    }

    public static func parseWaitMinutes(_ raw: String?) -> Int? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != "--", trimmed != "-" else { return nil }
        let digits = trimmed.prefix { $0.isNumber }
        if let val = Int(digits), val >= 0, val <= 180 {
            return val
        }
        let matches = trimmed.split { !$0.isNumber }
        if let first = matches.first, let val = Int(first), val >= 0, val <= 180 {
            return val
        }
        return nil
    }

    /// Practical on-device wait-time estimator: measures the gap (queue dwell) between
    /// the end of a run and the start of the immediately following lift ride (1..30 min).
    public static func estimateObservedWaitMinutes(from segments: [SkiSegment]) -> [String: Int] {
        guard segments.count >= 2 else { return [:] }
        var observed: [String: [Int]] = [:]
        for idx in 1..<segments.count {
            let prev = segments[idx - 1]
            let curr = segments[idx]
            guard prev.kind == .run, curr.kind == .lift,
                  let liftName = curr.matchedName, !liftName.hasPrefix("Unnamed") else { continue }
            let dwellSeconds = curr.startDate.timeIntervalSince(prev.endDate)
            // Ignore zero/negative gaps or long lodge breaks (> 25 min).
            guard dwellSeconds >= 45, dwellSeconds <= 25 * 60 else { continue }
            let minutes = max(1, Int((dwellSeconds / 60.0).rounded()))
            observed[normalize(liftName), default: []].append(minutes)
        }
        var result: [String: Int] = [:]
        for (key, vals) in observed {
            let sorted = vals.sorted()
            result[key] = sorted[sorted.count / 2]
        }
        return result
    }

    /// Enriches a lift snapshot with on-device observed wait times when official wait times are absent.
    public static func mergingObservedWaits(
        into snapshot: LiftStatusSnapshot,
        segments: [SkiSegment]
    ) -> LiftStatusSnapshot {
        let observed = estimateObservedWaitMinutes(from: segments)
        guard !observed.isEmpty else { return snapshot }
        var copy = snapshot
        copy.lifts = copy.lifts.map { lift in
            if lift.waitMinutes != nil { return lift }
            if let est = observed[lift.normalizedName] {
                var updated = lift
                updated.waitMinutes = est
                updated.waitSource = .observedSession
                return updated
            }
            return lift
        }
        return copy
    }
}

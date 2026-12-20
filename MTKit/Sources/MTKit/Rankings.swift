import Foundation

// Ranking tab: cross-conference team stat boards from `GET /api/leaderboards`
// (Android SB-1902, web SB-1785/1795/1796/1817). Absent is "—", never 0.

public struct LeaderboardsResult: Codable, Sendable, Equatable {
    public var league: String
    public var ageGroup: AgeGroup?
    public var boards: [StatBoard]?
    public var unranked: [LeaderRow]?
    public var unrankedCount: Int
    public var coverage: LeaderboardsCoverage?
    /// Set when the age group has nothing played: boards come back empty.
    public var reason: String?

    public init(league: String = "", ageGroup: AgeGroup? = nil, boards: [StatBoard]? = nil,
                unranked: [LeaderRow]? = nil, unrankedCount: Int = 0,
                coverage: LeaderboardsCoverage? = nil, reason: String? = nil) {
        self.league = league
        self.ageGroup = ageGroup
        self.boards = boards
        self.unranked = unranked
        self.unrankedCount = unrankedCount
        self.coverage = coverage
        self.reason = reason
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        league = try c.decodeIfPresent(String.self, forKey: .league) ?? ""
        ageGroup = try c.decodeIfPresent(AgeGroup.self, forKey: .ageGroup)
        boards = try c.decodeIfPresent([StatBoard].self, forKey: .boards)
        unranked = try c.decodeIfPresent([LeaderRow].self, forKey: .unranked)
        unrankedCount = try c.decodeIfPresent(Int.self, forKey: .unrankedCount) ?? 0
        coverage = try c.decodeIfPresent(LeaderboardsCoverage.self, forKey: .coverage)
        reason = try c.decodeIfPresent(String.self, forKey: .reason)
    }
}

public struct StatBoard: Codable, Sendable, Equatable, Identifiable {
    public var key: String
    public var title: String
    /// "per_game" values print with two decimals.
    public var variant: String?
    public var rows: [LeaderRow]

    public var id: String { key }

    public init(key: String, title: String = "", variant: String? = nil, rows: [LeaderRow] = []) {
        self.key = key
        self.title = title
        self.variant = variant
        self.rows = rows
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.decode(String.self, forKey: .key)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        variant = try c.decodeIfPresent(String.self, forKey: .variant)
        rows = try c.decodeIfPresent([LeaderRow].self, forKey: .rows) ?? []
    }
}

public struct LeaderTeam: Codable, Sendable, Equatable {
    public var id: Int
    public var name: String
    public var clubName: String?

    public init(id: Int, name: String = "", clubName: String? = nil) {
        self.id = id
        self.name = name
        self.clubName = clubName
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        clubName = try c.decodeIfPresent(String.self, forKey: .clubName)
    }
}

public struct LeaderRow: Codable, Sendable, Equatable {
    /// Nil in `unranked`: under the minimum matches.
    public var rank: Int?
    public var team: LeaderTeam
    public var clubId: Int?
    public var conference: String?
    public var noConference: Bool
    public var gp: Int?
    public var w: Int?
    public var d: Int?
    public var l: Int?
    public var value: Double?
    public var proGames: Int?

    public init(rank: Int? = nil, team: LeaderTeam, clubId: Int? = nil, conference: String? = nil,
                noConference: Bool = false, gp: Int? = nil, w: Int? = nil, d: Int? = nil, l: Int? = nil,
                value: Double? = nil, proGames: Int? = nil) {
        self.rank = rank
        self.team = team
        self.clubId = clubId
        self.conference = conference
        self.noConference = noConference
        self.gp = gp
        self.w = w
        self.d = d
        self.l = l
        self.value = value
        self.proGames = proGames
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        rank = try c.decodeIfPresent(Int.self, forKey: .rank)
        team = try c.decode(LeaderTeam.self, forKey: .team)
        clubId = try c.decodeIfPresent(Int.self, forKey: .clubId)
        conference = try c.decodeIfPresent(String.self, forKey: .conference)
        noConference = try c.decodeIfPresent(Bool.self, forKey: .noConference) ?? false
        gp = try c.decodeIfPresent(Int.self, forKey: .gp)
        w = try c.decodeIfPresent(Int.self, forKey: .w)
        d = try c.decodeIfPresent(Int.self, forKey: .d)
        l = try c.decodeIfPresent(Int.self, forKey: .l)
        value = try c.decodeIfPresent(Double.self, forKey: .value)
        proGames = try c.decodeIfPresent(Int.self, forKey: .proGames)
    }
}

public struct LeaderboardsCoverage: Codable, Sendable, Equatable {
    public var teams: Int
    public var conferences: Int
    public var minGp: Int
    public var note: String

    public init(teams: Int = 0, conferences: Int = 0, minGp: Int = 6, note: String = "") {
        self.teams = teams
        self.conferences = conferences
        self.minGp = minGp
        self.note = note
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        teams = try c.decodeIfPresent(Int.self, forKey: .teams) ?? 0
        conferences = try c.decodeIfPresent(Int.self, forKey: .conferences) ?? 0
        minGp = try c.decodeIfPresent(Int.self, forKey: .minGp) ?? 6
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
    }
}

/// How the Ranking tab reads a `LeaderboardsResult` (Android `Rankings.kt`).
public enum Rankings {
    /// Leaderboards cover a top-level league's conferences; Flex has none of its own.
    public static let ageGroups = ["U15", "U16", "U17", "U19"]
    public static let league = "Homegrown"
    public static let limit = 20
    /// Per-match boards and the two records, in the web's order.
    public static let boardOrder = ["ppg", "gf_pg", "ga_pg", "gd_pg", "unbeaten", "pro_wins"]
    /// The web's line (SB-2152); the full note is one tap away.
    public static let counted = "League and Flex only. Fest not counted."

    /// The boards shown, in the web's order; unknown keys are dropped.
    public static func boards(_ result: LeaderboardsResult?) -> [StatBoard] {
        let byKey = Dictionary((result?.boards ?? []).map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        return boardOrder.compactMap { byKey[$0] }
    }

    /// `wanted` if it is still offered, else the first board.
    public static func resolveBoard(_ boards: [StatBoard], wanted: String?) -> StatBoard? {
        boards.first { $0.key == wanted } ?? boards.first
    }

    public static func isEmpty(_ result: LeaderboardsResult) -> Bool {
        if result.reason != nil { return true }
        return boards(result).allSatisfy(\.rows.isEmpty) && (result.unranked ?? []).isEmpty
    }

    private static func plural(_ n: Int, _ word: String) -> String { n == 1 ? word : "\(word)s" }

    /// "84 U15 Homegrown teams · 8 conferences · min 6 matches".
    public static func coverageLine(_ result: LeaderboardsResult, selectedAge: String) -> String? {
        guard let c = result.coverage else { return nil }
        let age = result.ageGroup?.name.isEmpty == false ? result.ageGroup!.name : selectedAge
        let league = result.league.isEmpty ? Self.league : result.league
        return "\(c.teams) \(age) \(league) \(plural(c.teams, "team")) · "
            + "\(c.conferences) \(plural(c.conferences, "conference")) · min \(c.minGp) matches"
    }

    /// The API ranks; ties share a rank (1, 1, 3) and read "T1".
    public static func rankLabel(_ rows: [LeaderRow], _ i: Int) -> String {
        guard let rank = rows[i].rank else { return "—" }
        let tied = (i > 0 && rows[i - 1].rank == rank) || (i < rows.count - 1 && rows[i + 1].rank == rank)
        return tied ? "T\(rank)" : "\(rank)"
    }

    private static func two(_ v: Double) -> String { String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), v) }

    /// The board's number for a row: "2.14", "+1.20", "9-3-0", "2 of 3".
    public static func formatValue(_ board: StatBoard, _ row: LeaderRow) -> String {
        let dash = "—"
        switch board.key {
        case "unbeaten":
            guard let w = row.w else { return dash }
            return "\(w)-\(row.d.map(String.init) ?? dash)-\(row.l.map(String.init) ?? dash)"
        case "pro_wins":
            guard let v = row.value, let games = row.proGames else { return dash }
            return "\(Int(v)) of \(games)"
        case "gd_pg":
            guard let v = row.value else { return dash }
            return v > 0 ? "+\(two(v))" : two(v)
        default:
            guard let v = row.value else { return dash }
            if board.variant == "per_game" { return two(v) }
            if v == v.rounded(.down), abs(v) < 1e15 { return "\(Int64(v))" }
            return "\(v)"
        }
    }

    /// The club, when it differs from the team name.
    public static func clubPrefix(_ row: LeaderRow) -> String? {
        guard let club = row.team.clubName, !club.trimmingCharacters(in: .whitespaces).isEmpty,
              club != row.team.name else { return nil }
        return club
    }

    /// The conference, "—" when unknown, nil for a team in no conference (shown as a chip).
    public static func conference(_ row: LeaderRow) -> String? {
        if row.noConference { return nil }
        guard let conference = row.conference, !conference.trimmingCharacters(in: .whitespaces).isEmpty else {
            return "—"
        }
        return conference
    }

    public static func matchesPlayed(_ row: LeaderRow) -> String { "P \(row.gp.map(String.init) ?? "—")" }

    public static func unrankedTitle(minGp: Int, count: Int) -> String {
        "Too few matches (under \(minGp)) — not ranked · \(count) \(plural(count, "team"))"
    }

    /// "+12 more" when the list was cut short.
    public static func unrankedMore(count: Int, shown: Int) -> String? {
        count > shown ? "+\(count - shown) more" : nil
    }
}

extension APIClient {
    public func leaderboards(ageGroup: String, league: String = Rankings.league,
                             limit: Int = Rankings.limit) async throws -> LeaderboardsResult {
        try await get("/api/leaderboards", query: ["age_group": ageGroup, "league": league, "limit": String(limit)])
    }
}

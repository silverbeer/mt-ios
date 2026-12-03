import Foundation

// Tournaments (Cups tab), read-only. Wire shapes follow the Android client's
// Dtos.kt (SB-324, SB-1884): `GET /api/tournaments` and `/api/tournaments/{id}`.

public struct TournamentSummary: Codable, Sendable, Equatable, Identifiable, Hashable {
    public var id: Int
    public var name: String
    public var seasonId: Int?
    public var startDate: String?
    public var endDate: String?
    public var location: String?
    public var description: String?
    public var ageGroups: [AgeGroup]
    public var matchCount: Int
    /// Up to five admin messages, one per line (SB-1977, web SB-1973); nil when none.
    public var announcement: String?
    public var isActive: Bool?

    public init(id: Int, name: String = "", seasonId: Int? = nil, startDate: String? = nil,
                endDate: String? = nil, location: String? = nil, description: String? = nil,
                ageGroups: [AgeGroup] = [], matchCount: Int = 0, announcement: String? = nil,
                isActive: Bool? = nil) {
        self.id = id
        self.name = name
        self.seasonId = seasonId
        self.startDate = startDate
        self.endDate = endDate
        self.location = location
        self.description = description
        self.ageGroups = ageGroups
        self.matchCount = matchCount
        self.announcement = announcement
        self.isActive = isActive
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        seasonId = try c.decodeIfPresent(Int.self, forKey: .seasonId)
        startDate = try c.decodeIfPresent(String.self, forKey: .startDate)
        endDate = try c.decodeIfPresent(String.self, forKey: .endDate)
        location = try c.decodeIfPresent(String.self, forKey: .location)
        description = try c.decodeIfPresent(String.self, forKey: .description)
        ageGroups = try c.decodeIfPresent([AgeGroup].self, forKey: .ageGroups) ?? []
        matchCount = try c.decodeIfPresent(Int.self, forKey: .matchCount) ?? 0
        announcement = try c.decodeIfPresent(String.self, forKey: .announcement)
        isActive = try c.decodeIfPresent(Bool.self, forKey: .isActive)
    }

    /// Over this many matches the unpaged detail endpoint would hit the backend's
    /// 1,000-row cap, so the tournament is read a day at a time instead (SB-1884).
    public static let largeThreshold = 300

    public var isLarge: Bool { matchCount > Self.largeThreshold }

    /// "2026-12-05 – 2026-12-09", or the one date, or nil.
    public var dateRange: String? {
        let dates = [startDate, endDate].compactMap { $0 }
        guard let first = dates.first else { return nil }
        return dates.count == 2 && dates[0] != dates[1] ? "\(first) – \(dates[1])" : first
    }
}

public struct TournamentTeamRef: Codable, Sendable, Equatable, Hashable {
    public var id: Int
    public var name: String

    public init(id: Int, name: String = "") {
        self.id = id
        self.name = name
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
    }
}

public struct TournamentMatch: Codable, Sendable, Equatable, Identifiable, Hashable {
    public var id: Int
    public var matchDate: String?
    public var scheduledKickoff: String?
    public var matchStatus: MatchStatus?
    public var homeScore: Int?
    public var awayScore: Int?
    public var homePenaltyScore: Int?
    public var awayPenaltyScore: Int?
    public var tournamentGroup: String?
    public var tournamentRound: String?
    public var tournamentRoundOrder: Int?
    public var ageGroup: AgeGroup?
    public var homeTeam: TournamentTeamRef?
    public var awayTeam: TournamentTeamRef?
    /// The pitch, from the feed (SB-1874).
    public var location: String?
    public var stageKey: String?
    public var stageLabel: String?
    public var stageGroup: String?
    /// Each side's club, `{id, name, ...}`; only id and name are read (no crests).
    public var homeTeamClub: TournamentTeamRef?
    public var awayTeamClub: TournamentTeamRef?
    /// "Homegrown", "Academy" or nil: which league's showcase each side is in (SB-1968).
    public var homeTeamLeague: String?
    public var awayTeamLeague: String?

    public init(id: Int, matchDate: String? = nil, scheduledKickoff: String? = nil, matchStatus: MatchStatus? = nil,
                homeScore: Int? = nil, awayScore: Int? = nil,
                homePenaltyScore: Int? = nil, awayPenaltyScore: Int? = nil,
                tournamentGroup: String? = nil, tournamentRound: String? = nil, tournamentRoundOrder: Int? = nil,
                ageGroup: AgeGroup? = nil, homeTeam: TournamentTeamRef? = nil, awayTeam: TournamentTeamRef? = nil,
                location: String? = nil, stageKey: String? = nil, stageLabel: String? = nil, stageGroup: String? = nil,
                homeTeamClub: TournamentTeamRef? = nil, awayTeamClub: TournamentTeamRef? = nil,
                homeTeamLeague: String? = nil, awayTeamLeague: String? = nil) {
        self.id = id
        self.matchDate = matchDate
        self.scheduledKickoff = scheduledKickoff
        self.matchStatus = matchStatus
        self.homeScore = homeScore
        self.awayScore = awayScore
        self.homePenaltyScore = homePenaltyScore
        self.awayPenaltyScore = awayPenaltyScore
        self.tournamentGroup = tournamentGroup
        self.tournamentRound = tournamentRound
        self.tournamentRoundOrder = tournamentRoundOrder
        self.ageGroup = ageGroup
        self.homeTeam = homeTeam
        self.awayTeam = awayTeam
        self.location = location
        self.stageKey = stageKey
        self.stageLabel = stageLabel
        self.stageGroup = stageGroup
        self.homeTeamClub = homeTeamClub
        self.awayTeamClub = awayTeamClub
        self.homeTeamLeague = homeTeamLeague
        self.awayTeamLeague = awayTeamLeague
    }

    public var status: MatchStatus { matchStatus ?? .scheduled }
    public var hasScore: Bool { homeScore != nil && awayScore != nil }
    public var hasPenalties: Bool { homePenaltyScore != nil && awayPenaltyScore != nil }
}

public struct TournamentDetail: Codable, Sendable, Equatable, Identifiable {
    public var id: Int
    public var name: String
    public var startDate: String?
    public var endDate: String?
    public var location: String?
    public var description: String?
    public var ageGroups: [AgeGroup]
    public var matches: [TournamentMatch]

    public init(id: Int, name: String = "", startDate: String? = nil, endDate: String? = nil,
                location: String? = nil, description: String? = nil,
                ageGroups: [AgeGroup] = [], matches: [TournamentMatch] = []) {
        self.id = id
        self.name = name
        self.startDate = startDate
        self.endDate = endDate
        self.location = location
        self.description = description
        self.ageGroups = ageGroups
        self.matches = matches
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        startDate = try c.decodeIfPresent(String.self, forKey: .startDate)
        endDate = try c.decodeIfPresent(String.self, forKey: .endDate)
        location = try c.decodeIfPresent(String.self, forKey: .location)
        description = try c.decodeIfPresent(String.self, forKey: .description)
        ageGroups = try c.decodeIfPresent([AgeGroup].self, forKey: .ageGroups) ?? []
        matches = try c.decodeIfPresent([TournamentMatch].self, forKey: .matches) ?? []
    }
}

/// Group-stage standings computed from a group's matches: 3/1/0, then goal
/// difference, goals for and name. Completed and forfeited matches count.
public enum TournamentStandings {
    public struct Row: Sendable, Equatable, Identifiable {
        public var teamId: Int
        public var teamName: String
        public var played = 0
        public var wins = 0
        public var draws = 0
        public var losses = 0
        public var goalsFor = 0
        public var goalsAgainst = 0

        public var id: Int { teamId }
        public var goalDifference: Int { goalsFor - goalsAgainst }
        public var points: Int { wins * 3 + draws }
    }

    public static func compute(_ matches: [TournamentMatch]) -> [Row] {
        var rows: [Int: Row] = [:]
        for match in matches where match.status.isFinal {
            guard let home = match.homeTeam, let away = match.awayTeam,
                  let hs = match.homeScore, let aws = match.awayScore else { continue }
            var h = rows[home.id] ?? Row(teamId: home.id, teamName: home.name)
            var a = rows[away.id] ?? Row(teamId: away.id, teamName: away.name)
            h.played += 1; a.played += 1
            h.goalsFor += hs; h.goalsAgainst += aws
            a.goalsFor += aws; a.goalsAgainst += hs
            if hs > aws { h.wins += 1; a.losses += 1 } else if hs < aws { a.wins += 1; h.losses += 1 } else {
                h.draws += 1; a.draws += 1
            }
            rows[home.id] = h
            rows[away.id] = a
        }
        return rows.values.sorted {
            if $0.points != $1.points { return $0.points > $1.points }
            if $0.goalDifference != $1.goalDifference { return $0.goalDifference > $1.goalDifference }
            if $0.goalsFor != $1.goalsFor { return $0.goalsFor > $1.goalsFor }
            return $0.teamName < $1.teamName
        }
    }
}

/// A tournament's matches laid out for reading: groups alphabetically (each with
/// its standings), then knockout rounds in round order, then anything unfiled.
public struct TournamentLayout: Sendable, Equatable {
    public struct Section: Sendable, Equatable, Identifiable {
        public enum Kind: Sendable, Equatable { case group, round, other }
        public var kind: Kind
        public var title: String
        public var matches: [TournamentMatch]
        /// Only for a group.
        public var standings: [TournamentStandings.Row]
        public var id: String { "\(kind)-\(title)" }
    }

    public var sections: [Section]

    public init(_ matches: [TournamentMatch]) {
        let ordered = matches.sorted(by: Self.chronological)
        let grouped = Dictionary(grouping: ordered.filter { $0.tournamentGroup != nil }) { $0.tournamentGroup! }
        var sections = grouped.keys.sorted().map { group in
            Section(kind: .group, title: "Group \(group)", matches: grouped[group]!,
                    standings: TournamentStandings.compute(grouped[group]!))
        }

        let knockout = ordered.filter { $0.tournamentGroup == nil && $0.tournamentRound != nil }
        var roundOrder: [String: Int] = [:]
        for match in knockout {
            let order = match.tournamentRoundOrder ?? .max
            roundOrder[match.tournamentRound!] = min(roundOrder[match.tournamentRound!] ?? .max, order)
        }
        let rounds = roundOrder.keys.sorted { (roundOrder[$0]!, $0) < (roundOrder[$1]!, $1) }
        sections += rounds.map { round in
            Section(kind: .round, title: round, matches: knockout.filter { $0.tournamentRound == round }, standings: [])
        }

        let rest = ordered.filter { $0.tournamentGroup == nil && $0.tournamentRound == nil }
        if !rest.isEmpty { sections.append(Section(kind: .other, title: "Matches", matches: rest, standings: [])) }
        self.sections = sections
    }

    /// Date, then kickoff, then id; undated last.
    static func chronological(_ a: TournamentMatch, _ b: TournamentMatch) -> Bool {
        let ka = (a.matchDate ?? "~", a.scheduledKickoff ?? "~", a.id)
        let kb = (b.matchDate ?? "~", b.scheduledKickoff ?? "~", b.id)
        return ka < kb
    }
}

/// The season a season picker opens on: the current one, else the newest.
public enum SeasonPick {
    public static func current(_ seasons: [Season]) -> Season? {
        seasons.first { $0.isCurrent == true }
            ?? seasons.max { ($0.startDate ?? "", $0.id) < ($1.startDate ?? "", $1.id) }
    }
}

extension APIClient {
    public func tournaments(seasonId: Int?) async throws -> [TournamentSummary] {
        try await get("/api/tournaments", query: ["season_id": seasonId.map(String.init)])
    }

    public func tournament(id: Int) async throws -> TournamentDetail {
        try await get("/api/tournaments/\(id)")
    }
}

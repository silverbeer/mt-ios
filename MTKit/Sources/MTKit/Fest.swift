import Foundation

// Large tournaments (MLS NEXT Fest), read a page at a time. Wire shapes follow the
// Android client's Dtos.kt (SB-1884, SB-1885, SB-1886); contract: missing-table
// docs/features/TOURNAMENTS.md "Large tournaments".
//
// Facets are tri-state: a nil list is "not known" (hide the control, claim nothing),
// an empty one is "counted, none". Counts are nil when not counted, never 0.

/// One page of `GET /api/tournaments/{id}/matches`, day → kickoff → id.
public struct TournamentMatchPage: Codable, Sendable, Equatable {
    public var matches: [TournamentMatch]
    public var total: Int
    public var limit: Int
    public var offset: Int

    public init(matches: [TournamentMatch] = [], total: Int = 0, limit: Int = 0, offset: Int = 0) {
        self.matches = matches
        self.total = total
        self.limit = limit
        self.offset = offset
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        matches = try c.decodeIfPresent([TournamentMatch].self, forKey: .matches) ?? []
        total = try c.decodeIfPresent(Int.self, forKey: .total) ?? 0
        limit = try c.decodeIfPresent(Int.self, forKey: .limit) ?? 0
        offset = try c.decodeIfPresent(Int.self, forKey: .offset) ?? 0
    }
}

/// What a large tournament's matches can be filtered by: `GET /api/tournaments/{id}/filters`.
public struct TournamentFilters: Codable, Sendable, Equatable {
    public var facetsAvailable: Bool
    public var ageGroups: [FilterAgeGroup]
    public var groups: [FilterGroup]?
    public var days: [FilterDay]?
    public var conferences: [FilterConference]?
    public var unplaced: FilterUnplaced?
    public var leagues: [FilterLeague]?
    public var stages: [FilterStage]?
    public var unstagedCount: Int?
    /// The venue's date (YYYY-MM-DD): "today" means the venue's day.
    public var today: String?

    public init(facetsAvailable: Bool = false, ageGroups: [FilterAgeGroup] = [], groups: [FilterGroup]? = nil,
                days: [FilterDay]? = nil, conferences: [FilterConference]? = nil, unplaced: FilterUnplaced? = nil,
                leagues: [FilterLeague]? = nil, stages: [FilterStage]? = nil, unstagedCount: Int? = nil,
                today: String? = nil) {
        self.facetsAvailable = facetsAvailable
        self.ageGroups = ageGroups
        self.groups = groups
        self.days = days
        self.conferences = conferences
        self.unplaced = unplaced
        self.leagues = leagues
        self.stages = stages
        self.unstagedCount = unstagedCount
        self.today = today
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        facetsAvailable = try c.decodeIfPresent(Bool.self, forKey: .facetsAvailable) ?? false
        ageGroups = try c.decodeIfPresent([FilterAgeGroup].self, forKey: .ageGroups) ?? []
        groups = try c.decodeIfPresent([FilterGroup].self, forKey: .groups)
        days = try c.decodeIfPresent([FilterDay].self, forKey: .days)
        conferences = try c.decodeIfPresent([FilterConference].self, forKey: .conferences)
        unplaced = try c.decodeIfPresent(FilterUnplaced.self, forKey: .unplaced)
        leagues = try c.decodeIfPresent([FilterLeague].self, forKey: .leagues)
        stages = try c.decodeIfPresent([FilterStage].self, forKey: .stages)
        unstagedCount = try c.decodeIfPresent(Int.self, forKey: .unstagedCount)
        today = try c.decodeIfPresent(String.self, forKey: .today)
    }
}

public struct FilterAgeGroup: Codable, Sendable, Equatable, Identifiable, Hashable {
    public var id: Int
    public var name: String
    public var matches: Int?
    public var matchesOnDate: Int?

    public init(id: Int, name: String = "", matches: Int? = nil, matchesOnDate: Int? = nil) {
        self.id = id
        self.name = name
        self.matches = matches
        self.matchesOnDate = matchesOnDate
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        matches = try c.decodeIfPresent(Int.self, forKey: .matches)
        matchesOnDate = try c.decodeIfPresent(Int.self, forKey: .matchesOnDate)
    }
}

public struct FilterGroup: Codable, Sendable, Equatable, Hashable {
    /// The stored `tournament_group`, as `group=` takes it.
    public var key: String
    public var division: String?
    public var label: String?
    public var stage: String?
    public var round: String?
    public var matches: Int?

    public init(key: String, division: String? = nil, label: String? = nil, stage: String? = nil,
                round: String? = nil, matches: Int? = nil) {
        self.key = key
        self.division = division
        self.label = label
        self.stage = stage
        self.round = round
        self.matches = matches
    }
}

public struct FilterDay: Codable, Sendable, Equatable, Hashable {
    public var date: String
    public var count: Int?

    public init(date: String, count: Int? = nil) {
        self.date = date
        self.count = count
    }
}

public struct FilterConference: Codable, Sendable, Equatable, Identifiable, Hashable {
    public var id: Int
    public var name: String
    public var league: String?
    public var teamCount: Int?

    public init(id: Int, name: String = "", league: String? = nil, teamCount: Int? = nil) {
        self.id = id
        self.name = name
        self.league = league
        self.teamCount = teamCount
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        league = try c.decodeIfPresent(String.self, forKey: .league)
        teamCount = try c.decodeIfPresent(Int.self, forKey: .teamCount)
    }
}

public struct FilterUnplaced: Codable, Sendable, Equatable, Hashable {
    public var count: Int?
    public var total: Int?

    public init(count: Int? = nil, total: Int? = nil) {
        self.count = count
        self.total = total
    }
}

public struct FilterLeague: Codable, Sendable, Equatable, Hashable {
    public var league: String
    public var matchCount: Int?
    public var teamCount: Int?

    public init(league: String, matchCount: Int? = nil, teamCount: Int? = nil) {
        self.league = league
        self.matchCount = matchCount
        self.teamCount = teamCount
    }
}

public struct FilterStage: Codable, Sendable, Equatable, Hashable {
    public var key: String
    public var label: String?
    public var count: Int?

    public init(key: String, label: String? = nil, count: Int? = nil) {
        self.key = key
        self.label = label
        self.count = count
    }
}

/// One hit of `GET /api/tournaments/{id}/teams?q=`. `logo_url` is not read: the app
/// shows no crests.
public struct TournamentTeam: Codable, Sendable, Equatable, Identifiable, Hashable {
    public var teamId: Int
    public var name: String
    public var clubId: Int?
    public var clubName: String?
    public var ageGroups: [AgeGroup]
    /// Nil when in no conference or both, or unknown when `leagueKnown` is false.
    public var league: String?
    public var leagueKnown: Bool

    public var id: Int { teamId }

    public init(teamId: Int, name: String = "", clubId: Int? = nil, clubName: String? = nil,
                ageGroups: [AgeGroup] = [], league: String? = nil, leagueKnown: Bool = true) {
        self.teamId = teamId
        self.name = name
        self.clubId = clubId
        self.clubName = clubName
        self.ageGroups = ageGroups
        self.league = league
        self.leagueKnown = leagueKnown
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        teamId = try c.decode(Int.self, forKey: .teamId)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        clubId = try c.decodeIfPresent(Int.self, forKey: .clubId)
        clubName = try c.decodeIfPresent(String.self, forKey: .clubName)
        ageGroups = try c.decodeIfPresent([AgeGroup].self, forKey: .ageGroups) ?? []
        league = try c.decodeIfPresent(String.self, forKey: .league)
        leagueKnown = try c.decodeIfPresent(Bool.self, forKey: .leagueKnown) ?? true
    }
}

/// What one page request asks for; a page answered for another key is dropped.
public struct FestPageKey: Sendable, Hashable {
    public var ageGroupId: Int?
    public var day: String?
    public var selection: FestFilters.Selection
    /// Team mode: one team's whole schedule, every day, no filters.
    public var teamId: Int?

    public init(ageGroupId: Int?, day: String?, selection: FestFilters.Selection = .init(), teamId: Int? = nil) {
        self.ageGroupId = ageGroupId
        self.day = day
        self.selection = selection
        self.teamId = teamId
    }
}

extension APIClient {
    public func tournamentMatches(id: Int, ageGroupId: Int? = nil, onDate: String? = nil, group: String? = nil,
                                  round: String? = nil, conferenceId: Int? = nil, league: String? = nil,
                                  teamId: Int? = nil, stage: String? = nil, limit: Int? = nil,
                                  offset: Int? = nil, clubId: Int? = nil) async throws -> TournamentMatchPage {
        try await get("/api/tournaments/\(id)/matches", query: [
            "age_group_id": ageGroupId.map(String.init),
            "on_date": onDate,
            "group": group,
            "round": round,
            "conference_id": conferenceId.map(String.init),
            "league": league,
            "team_id": teamId.map(String.init),
            "stage": stage,
            "club_id": clubId.map(String.init),
            "limit": limit.map(String.init),
            "offset": offset.map(String.init),
        ])
    }

    /// One page for `key`, `FestSchedule.pageSize` rows from `offset`. `groups` (the
    /// filters' Group options) decide the `round=` a selected group is sent with.
    public func festPage(tournamentId: Int, key: FestPageKey, groups: [FilterGroup]?,
                         offset: Int) async throws -> TournamentMatchPage {
        if let teamId = key.teamId {
            // A team's whole schedule: every day, every age it plays at.
            return try await tournamentMatches(id: tournamentId, ageGroupId: key.ageGroupId, teamId: teamId,
                                               limit: FestSchedule.pageSize, offset: offset)
        }
        return try await tournamentMatches(
            id: tournamentId, ageGroupId: key.ageGroupId, onDate: key.day, group: key.selection.group,
            round: FestFilters.groupRound(groups, key.selection), conferenceId: key.selection.conferenceId,
            league: key.selection.league, stage: key.selection.stage, limit: FestSchedule.pageSize, offset: offset)
    }

    public func tournamentFilters(id: Int, ageGroupId: Int? = nil, onDate: String? = nil) async throws
        -> TournamentFilters {
        try await get("/api/tournaments/\(id)/filters", query: [
            "age_group_id": ageGroupId.map(String.init),
            "on_date": onDate,
        ])
    }

    /// Teams whose team or club name contains `q`.
    public func tournamentTeams(id: Int, q: String, limit: Int? = nil) async throws -> [TournamentTeam] {
        try await get("/api/tournaments/\(id)/teams", query: ["q": q, "limit": limit.map(String.init)])
    }
}

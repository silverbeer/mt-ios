import Foundation

// Scouting — `GET /api/matches/{id}/matchup` (backend mt_tools/matchup.py
// MatchupResult + team_dossier.py TeamDossierResult; Android Dtos.kt SB-1897).
// Only the fields the Fest Match of the Day panel reads (SB-1975); Scouting
// (SB-1948) extends them. Every stat is optional: absent renders absent, never 0.

public struct Matchup: Codable, Sendable, Equatable {
    public var home: MatchupSide?
    public var away: MatchupSide?

    public init(home: MatchupSide? = nil, away: MatchupSide? = nil) {
        self.home = home
        self.away = away
    }
}

public struct MatchupSide: Codable, Sendable, Equatable {
    public var dossier: TeamDossier?

    public init(dossier: TeamDossier? = nil) {
        self.dossier = dossier
    }
}

public struct TeamDossier: Codable, Sendable, Equatable {
    public var conferences: [ConferenceLine]?
    /// Newest first, as the API sends it.
    public var form: [FormEntry]?
    public var error: ToolError?

    public init(conferences: [ConferenceLine]? = nil, form: [FormEntry]? = nil, error: ToolError? = nil) {
        self.conferences = conferences
        self.form = form
        self.error = error
    }
}

/// The team in one of its tables. Null stats: no counted result there yet.
public struct ConferenceLine: Codable, Sendable, Equatable {
    /// "league", "flex" or "pathway".
    public var kind: String
    public var division: DivisionRef?
    public var position: Int?
    public var tableSize: Int?
    public var wins: Int?
    public var draws: Int?
    public var losses: Int?
    /// Points per game in this table.
    public var ppg: Double?
    public var noResults: Bool

    public init(kind: String = "league", division: DivisionRef? = nil, position: Int? = nil, tableSize: Int? = nil,
                wins: Int? = nil, draws: Int? = nil, losses: Int? = nil, ppg: Double? = nil,
                noResults: Bool = false) {
        self.kind = kind
        self.division = division
        self.position = position
        self.tableSize = tableSize
        self.wins = wins
        self.draws = draws
        self.losses = losses
        self.ppg = ppg
        self.noResults = noResults
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decodeIfPresent(String.self, forKey: .kind) ?? "league"
        division = try c.decodeIfPresent(DivisionRef.self, forKey: .division)
        position = try c.decodeIfPresent(Int.self, forKey: .position)
        tableSize = try c.decodeIfPresent(Int.self, forKey: .tableSize)
        wins = try c.decodeIfPresent(Int.self, forKey: .wins)
        draws = try c.decodeIfPresent(Int.self, forKey: .draws)
        losses = try c.decodeIfPresent(Int.self, forKey: .losses)
        ppg = try c.decodeIfPresent(Double.self, forKey: .ppg)
        noResults = try c.decodeIfPresent(Bool.self, forKey: .noResults) ?? false
    }
}

public struct DivisionRef: Codable, Sendable, Equatable {
    public var id: Int?
    public var name: String

    public init(id: Int? = nil, name: String = "") {
        self.id = id
        self.name = name
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(Int.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
    }
}

public struct FormEntry: Codable, Sendable, Equatable {
    public var matchId: Int?
    /// "W", "D" or "L".
    public var result: String

    public init(matchId: Int? = nil, result: String = "") {
        self.matchId = matchId
        self.result = result
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        matchId = try c.decodeIfPresent(Int.self, forKey: .matchId)
        result = try c.decodeIfPresent(String.self, forKey: .result) ?? ""
    }
}

public struct ToolError: Codable, Sendable, Equatable {
    public var kind: String?
    public var message: String?

    public init(kind: String? = nil, message: String? = nil) {
        self.kind = kind
        self.message = message
    }
}

extension APIClient {
    /// Both teams of one match in their own tables (SB-1782). One side's dossier
    /// failure is that side's `dossier.error`, not a failed call.
    public func matchup(matchId: Int) async throws -> Matchup {
        try await get("/api/matches/\(matchId)/matchup")
    }
}

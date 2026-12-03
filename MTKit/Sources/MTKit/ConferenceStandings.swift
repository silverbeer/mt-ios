import Foundation

// Conference vs conference standings of one league at a large tournament (web
// SB-1971): each row is a conference, treated like a team, counting only finished
// matches between two different conferences of that league. Computed on the server,
// so it works for a tournament too big to hold in memory.

public enum ConferenceLeague: String, CaseIterable, Sendable, Identifiable {
    case homegrown, academy, ppp

    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .homegrown: "Homegrown"
        case .academy: "Academy"
        case .ppp: "Pro Player Pathway"
        }
    }
    public var short: String {
        switch self {
        case .homegrown: "Homegrown"
        case .academy: "Academy"
        case .ppp: "PPP"
        }
    }

    /// The Fest list's league filter ("Homegrown" / "Academy" / nil) to this view's.
    public static func initial(listLeague: String?) -> ConferenceLeague {
        listLeague == FestFilters.academy ? .academy : .homegrown
    }
}

public struct ConferenceRow: Codable, Sendable, Equatable, Identifiable {
    public var id: Int
    public var name: String
    public var mp: Int
    public var w: Int
    public var d: Int
    public var l: Int
    public var gf: Int
    public var ga: Int
    public var gd: Int
    public var pts: Int
    /// Nil when no match counted: no rate, never zero.
    public var ppg: Double?

    public init(id: Int, name: String = "", mp: Int = 0, w: Int = 0, d: Int = 0, l: Int = 0, gf: Int = 0,
                ga: Int = 0, gd: Int = 0, pts: Int = 0, ppg: Double? = nil) {
        self.id = id
        self.name = name
        self.mp = mp
        self.w = w
        self.d = d
        self.l = l
        self.gf = gf
        self.ga = ga
        self.gd = gd
        self.pts = pts
        self.ppg = ppg
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        mp = try c.decodeIfPresent(Int.self, forKey: .mp) ?? 0
        w = try c.decodeIfPresent(Int.self, forKey: .w) ?? 0
        d = try c.decodeIfPresent(Int.self, forKey: .d) ?? 0
        l = try c.decodeIfPresent(Int.self, forKey: .l) ?? 0
        gf = try c.decodeIfPresent(Int.self, forKey: .gf) ?? 0
        ga = try c.decodeIfPresent(Int.self, forKey: .ga) ?? 0
        gd = try c.decodeIfPresent(Int.self, forKey: .gd) ?? 0
        pts = try c.decodeIfPresent(Int.self, forKey: .pts) ?? 0
        ppg = try c.decodeIfPresent(Double.self, forKey: .ppg)
    }

    /// "1.67", or "—" with no counted match.
    public var ppgText: String { ppg.map { String(format: "%.2f", $0) } ?? "—" }
    public var gdText: String { gd > 0 ? "+\(gd)" : "\(gd)" }
}

/// What the table counts and what it leaves out, by reason.
public struct ConferenceCoverage: Codable, Sendable, Equatable {
    public var counted = 0
    public var total = 0
    public var sameConference = 0
    public var otherLeague = 0
    public var unplaced = 0
    public var qualifier = 0
    public var toPlay = 0

    public init(counted: Int = 0, total: Int = 0, sameConference: Int = 0, otherLeague: Int = 0,
                unplaced: Int = 0, qualifier: Int = 0, toPlay: Int = 0) {
        self.counted = counted
        self.total = total
        self.sameConference = sameConference
        self.otherLeague = otherLeague
        self.unplaced = unplaced
        self.qualifier = qualifier
        self.toPlay = toPlay
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        counted = try c.decodeIfPresent(Int.self, forKey: .counted) ?? 0
        total = try c.decodeIfPresent(Int.self, forKey: .total) ?? 0
        sameConference = try c.decodeIfPresent(Int.self, forKey: .sameConference) ?? 0
        otherLeague = try c.decodeIfPresent(Int.self, forKey: .otherLeague) ?? 0
        unplaced = try c.decodeIfPresent(Int.self, forKey: .unplaced) ?? 0
        qualifier = try c.decodeIfPresent(Int.self, forKey: .qualifier) ?? 0
        toPlay = try c.decodeIfPresent(Int.self, forKey: .toPlay) ?? 0
    }

    /// The table's denominator in words (web `coverageSentence`).
    public func sentence(label: String) -> String {
        func plural(_ n: Int, _ one: String, _ many: String) -> String { "\(n) \(n == 1 ? one : many)" }
        var parts: [String] = []
        if total == 0 {
            parts.append("No finished \(label) matches between conferences yet.")
        } else {
            parts.append("From \(counted) of \(plural(total, "finished match", "finished matches")) involving \(label) teams.")
            var left: [String] = []
            if otherLeague > 0 { left.append("\(otherLeague) against another league") }
            if unplaced > 0 { left.append("\(unplaced) against a team in no conference") }
            if sameConference > 0 { left.append("\(sameConference) within one conference") }
            if qualifier > 0 { left.append("\(qualifier) in the GA Cup qualifier") }
            if !left.isEmpty { parts.append("Left out: \(left.joined(separator: ", ")).") }
        }
        if toPlay > 0 { parts.append("\(plural(toPlay, "match", "matches")) still to play.") }
        return parts.joined(separator: " ")
    }
}

public struct ConferenceStandings: Codable, Sendable, Equatable {
    public var league: String
    public var label: String
    public var conferences: [ConferenceRow]
    public var coverage: ConferenceCoverage
    /// The conference the asked-for team plays for, to highlight.
    public var teamConferenceId: Int?

    public init(league: String = "", label: String = "", conferences: [ConferenceRow] = [],
                coverage: ConferenceCoverage = .init(), teamConferenceId: Int? = nil) {
        self.league = league
        self.label = label
        self.conferences = conferences
        self.coverage = coverage
        self.teamConferenceId = teamConferenceId
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        league = try c.decodeIfPresent(String.self, forKey: .league) ?? ""
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? ""
        conferences = try c.decodeIfPresent([ConferenceRow].self, forKey: .conferences) ?? []
        coverage = try c.decodeIfPresent(ConferenceCoverage.self, forKey: .coverage) ?? .init()
        teamConferenceId = try c.decodeIfPresent(Int.self, forKey: .teamConferenceId)
    }

    /// "Northeast (Pro Player Pathway)" reads as "Northeast" in the PPP table: the
    /// picker already says which league this is.
    public static func shortName(_ name: String, league: ConferenceLeague) -> String {
        guard league == .ppp else { return name }
        let trimmed = name.replacingOccurrences(of: #"\s*\(Pro Player Pathway\)\s*$"#, with: "",
                                                options: [.regularExpression, .caseInsensitive])
        return trimmed.isEmpty ? name : trimmed
    }

    /// A rank only for a conference that has played.
    public static func rankLabel(_ row: ConferenceRow, index: Int) -> String { row.mp > 0 ? "\(index + 1)" : "" }
}

extension APIClient {
    /// Signed in only.
    public func conferenceStandings(tournamentId: Int, league: ConferenceLeague, ageGroupId: Int?,
                                    teamId: Int?) async throws -> ConferenceStandings {
        try await get("/api/tournaments/\(tournamentId)/conference-standings", query: [
            "league": league.rawValue,
            "age_group_id": ageGroupId.map(String.init),
            "team_id": teamId.map(String.init),
        ])
    }
}

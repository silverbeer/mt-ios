import Foundation

// The MT Power Rating from `GET /api/rankings` (web SB-1809, SB-1810, SB-2139, SB-2145).
// Wording and rules follow the web's `powerRating.js`. Absent is left out, never 0.

// MARK: - Wire shapes

public struct PowerRatingResult: Decodable, Sendable, Equatable {
    public var league: String?
    public var ageGroup: String?
    public var season: String?
    /// The view served, which may not be the one asked for.
    public var view: PowerRating.ListView?
    public var conferences: [String]?
    public var run: Run?
    public var movementSince: Movement?
    public var publication: Publication?
    public var coverage: Coverage?
    public var tiers: [Tier]?
    public var teams: [PowerRatingRow]?
    public var unranked: [UnrankedRow]?
    /// Set when there is no run yet, or no list for this age group.
    public var reason: String?

    public struct Run: Decodable, Sendable, Equatable {
        public var computedAt: String?
    }

    /// The run a week earlier that movement is measured from; nil when there was none.
    public struct Movement: Decodable, Sendable, Equatable {
        public var computedAt: String?
    }

    public struct Publication: Decodable, Sendable, Equatable {
        public var national: Bool
        /// Why there is no national list.
        public var reason: String?
    }

    public struct Coverage: Decodable, Sendable, Equatable {
        public var minMatches: Int?
        public var note: String?
    }

    public struct Tier: Decodable, Sendable, Equatable {
        public var key: String
        public var label: String
        public var min: Int

        public init(key: String, label: String, min: Int) {
            self.key = key
            self.label = label
            self.min = min
        }
    }

    public struct UnrankedRow: Decodable, Sendable, Equatable, Identifiable {
        public var teamId: Int
        public var team: String
        public var conference: String?
        public var registeredDivision: String?
        public var mp: Int
        public var needed: Int?

        public var id: Int { teamId }
    }

    public var isEmpty: Bool { (teams ?? []).isEmpty && (unranked ?? []).isEmpty }
    /// The view to draw; a run with no view is read by conference.
    public var servedView: PowerRating.ListView { view ?? .conference }
    public var minMatches: Int { coverage?.minMatches ?? 6 }

    /// `wanted` while the run still has it, else the first conference.
    public func conference(wanted: String?) -> String? {
        let all = conferences ?? []
        return all.first { $0 == wanted } ?? all.first
    }

    /// The API orders these by conference, then place.
    public func rows(in conference: String?) -> [PowerRatingRow] {
        (teams ?? []).filter { conference == nil || $0.conference == conference }
    }

    /// Every unranked team in the national view, one conference's otherwise.
    public func unrankedRows(in conference: String?) -> [UnrankedRow] {
        let rows = unranked ?? []
        guard servedView == .conference, let conference else { return rows }
        return rows.filter { $0.conference == conference }
    }
}

public struct PowerRatingRow: Decodable, Sendable, Equatable, Identifiable {
    /// National place; nil in the conference view and for a team not comparable nationally.
    public var rank: Int?
    public var teamId: Int
    public var team: String
    public var rating: Int
    public var rankChange: Int?
    public var ratingChange: Int?
    public var w: Int
    public var d: Int
    public var l: Int
    public var mp: Int
    public var conference: String?
    /// The division of a team with no League match yet (SB-2148). Never a place.
    public var registeredDivision: String?
    public var conferenceRank: Int?
    public var tier: String?
    public var badges: [String]
    public var comparableNationally: Bool

    public var id: Int { teamId }

    public init(rank: Int? = nil, teamId: Int, team: String = "", rating: Int = 1500, rankChange: Int? = nil,
                ratingChange: Int? = nil, w: Int = 0, d: Int = 0, l: Int = 0, mp: Int = 0, conference: String? = nil,
                registeredDivision: String? = nil, conferenceRank: Int? = nil, tier: String? = nil,
                badges: [String] = [], comparableNationally: Bool = true) {
        self.rank = rank
        self.teamId = teamId
        self.team = team
        self.rating = rating
        self.rankChange = rankChange
        self.ratingChange = ratingChange
        self.w = w
        self.d = d
        self.l = l
        self.mp = mp
        self.conference = conference
        self.registeredDivision = registeredDivision
        self.conferenceRank = conferenceRank
        self.tier = tier
        self.badges = badges
        self.comparableNationally = comparableNationally
    }

    /// `convertFromSnakeCase` turns `rank_change_7d` into `rankChange7D`.
    private enum CodingKeys: String, CodingKey {
        case rank, teamId, team, rating, w, d, l, mp, conference, registeredDivision, conferenceRank, tier, badges
        case comparableNationally
        case rankChange = "rankChange7D", ratingChange = "ratingChange7D"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        rank = try c.decodeIfPresent(Int.self, forKey: .rank)
        teamId = try c.decode(Int.self, forKey: .teamId)
        team = try c.decode(String.self, forKey: .team)
        rating = try c.decode(Int.self, forKey: .rating)
        rankChange = try c.decodeIfPresent(Int.self, forKey: .rankChange)
        ratingChange = try c.decodeIfPresent(Int.self, forKey: .ratingChange)
        w = try c.decode(Int.self, forKey: .w)
        d = try c.decode(Int.self, forKey: .d)
        l = try c.decode(Int.self, forKey: .l)
        mp = try c.decode(Int.self, forKey: .mp)
        conference = try c.decodeIfPresent(String.self, forKey: .conference)
        registeredDivision = try c.decodeIfPresent(String.self, forKey: .registeredDivision)
        conferenceRank = try c.decodeIfPresent(Int.self, forKey: .conferenceRank)
        tier = try c.decodeIfPresent(String.self, forKey: .tier)
        badges = try c.decodeIfPresent([String].self, forKey: .badges) ?? []
        comparableNationally = try c.decodeIfPresent(Bool.self, forKey: .comparableNationally) ?? true
    }
}

/// One team in the latest run: why its rating is what it is.
public struct PowerRatingTeam: Decodable, Sendable, Equatable {
    public var team: String?
    public var listing: PowerRating.Listing?
    /// False with a `reason` when the team has no rated match.
    public var inRun: Bool
    public var rating: Int?
    public var rank: Int?
    public var conference: String?
    public var registeredDivision: String?
    public var conferenceRank: Int?
    public var badges: [String]?
    /// Matches still needed for a place; nil once ranked.
    public var needed: Int?
    public var mp: Int?
    public var w: Int?
    public var d: Int?
    public var l: Int?
    public var sos: Schedule?
    public var biggestMovers: [Move]?
    /// Every rated match, oldest first.
    public var deltas: [Move]?
    public var startRating: Int?
    /// Matches that moved nothing; nil when they could not be read.
    public var unrated: [Unrated]?
    /// One point per week, oldest first.
    public var history: [Point]?
    public var reason: String?

    public struct Schedule: Decodable, Sendable, Equatable {
        public var rating: Int?
        public var rank: Int?
        public var of: Int?
        public var scope: String?

        public init(rating: Int?, rank: Int? = nil, of: Int? = nil, scope: String? = nil) {
            self.rating = rating
            self.rank = rank
            self.of = of
            self.scope = scope
        }
    }

    public struct Move: Decodable, Sendable, Equatable, Identifiable {
        public var matchId: Int
        public var matchDate: String?
        public var opponent: String
        public var result: String
        public var goalsFor: Int?
        public var goalsAgainst: Int?
        public var penaltiesFor: Int?
        public var penaltiesAgainst: Int?
        /// Share of the points the team was expected to take; a draw counts half.
        public var expected: Double?
        public var delta: Double
        public var competition: String?
        public var ratingAfter: Int?
        public var opponentRating: Int?
        /// One of the team's first rated matches, worth double.
        public var doubled: Bool?

        public var id: Int { matchId }
    }

    public struct Unrated: Decodable, Sendable, Equatable, Identifiable {
        public var matchId: Int
        public var matchDate: String?
        public var opponent: String
        public var result: String?
        public var goalsFor: Int?
        public var goalsAgainst: Int?
        public var penaltiesFor: Int?
        public var penaltiesAgainst: Int?
        public var competition: String?
        public var reasonText: String?

        public var id: Int { matchId }
    }

    public struct Point: Decodable, Sendable, Equatable, Identifiable {
        public var runId: Int
        public var computedAt: String?
        public var rating: Int

        public var id: Int { runId }
    }
}

// MARK: - How it reads

public enum PowerRating {
    public static let league = "Homegrown"
    public static let ageGroups = ["U15", "U16", "U17", "U19"]
    /// Pro academies have a list of their own here only (SB-2139).
    public static let proListAgeGroups = ["U16", "U17", "U19"]

    public enum Listing: String, Codable, Sendable, CaseIterable {
        case homegrown, proAcademy = "pro_academy"

        public var title: String {
            switch self {
            case .homegrown: "Homegrown"
            case .proAcademy: "Pro academies"
            }
        }
    }

    public enum ListView: String, Codable, Sendable, CaseIterable {
        case national, conference

        public var title: String {
            switch self {
            case .national: "National"
            case .conference: "By conference"
            }
        }
    }

    public enum Direction: Sendable, Equatable { case up, down, flat, new }

    /// The choice is kept at U15, where there is no pro academy list, but Homegrown is shown.
    public static func listing(_ wanted: Listing, ageGroup: String) -> Listing {
        proListAgeGroups.contains(ageGroup) ? wanted : .homegrown
    }

    private static let minus = "−"

    /// 1642 → "1,642".
    public static func number(_ rating: Int) -> String {
        rating.formatted(.number.locale(Locale(identifier: "en_US")))
    }

    /// Halves round up, as JavaScript's `Math.round` does, so both apps show the same number.
    static func whole(_ value: Double) -> Int { Int((value + 0.5).rounded(.down)) }

    public static func percent(_ share: Double) -> String { "\(whole(share * 100))%" }

    /// 1 → "1st", 12 → "12th", 22 → "22nd".
    public static func ordinal(_ n: Int) -> String {
        if (11...13).contains(n % 100) { return "\(n)th" }
        return switch n % 10 {
        case 1: "\(n)st"
        case 2: "\(n)nd"
        case 3: "\(n)rd"
        default: "\(n)th"
        }
    }

    /// 24.4 → "+24", -57 → "−57", 0.3 → "±0".
    public static func signed(_ delta: Double) -> String {
        let n = whole(delta)
        return n > 0 ? "+\(number(n))" : n < 0 ? "\(minus)\(number(-n))" : "±0"
    }

    static func direction(_ delta: Double) -> Direction { delta > 0 ? .up : delta < 0 ? .down : .flat }

    public struct Change: Sendable, Equatable {
        public var text: String
        public var direction: Direction
        /// The same, for VoiceOver.
        public var spoken: String
    }

    /// Places and points over 7 days: "▲2 · +12", "▼1 · −8". With no run a week earlier there is
    /// nothing to show, never "▲0"; a team that was not in that run reads "New".
    public static func movement(rankChange: Int?, ratingChange: Int?, hasEarlierRun: Bool) -> Change? {
        if rankChange == nil, ratingChange == nil {
            return hasEarlierRun ? Change(text: "New", direction: .new, spoken: "new to the list") : nil
        }
        var parts: [String] = [], spoken: [String] = []
        if let places = rankChange, places != 0 {
            parts.append("\(places > 0 ? "▲" : "▼")\(abs(places))")
            spoken.append("\(places > 0 ? "up" : "down") \(abs(places)) \(abs(places) == 1 ? "place" : "places")")
        }
        if let points = ratingChange {
            parts.append(signed(Double(points)))
            spoken.append(points == 0 ? "rating unchanged"
                          : "rating \(points > 0 ? "up" : "down") \(abs(points))")
        }
        // Places lead; with no place change the points decide the colour.
        let lead = rankChange.flatMap { $0 == 0 ? nil : $0 } ?? ratingChange ?? 0
        return Change(text: parts.joined(separator: " · "), direction: direction(Double(lead)),
                      spoken: spoken.joined(separator: ", ") + " this week")
    }

    private static func dayFormatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        return formatter
    }

    /// "2026-12-15T10:00:04Z" → "Dec 15, 2026".
    public static func updated(_ computedAt: String?) -> String? {
        computedAt.flatMap(MTDate.timestamp).map(dayFormatter("MMM d, yyyy").string)
    }

    /// "2026-12-14" → "Dec 14".
    public static func matchDay(_ day: String?) -> String? {
        day.flatMap { MTDate.date(fromDay: String($0.prefix(10))) }.map(dayFormatter("MMM d").string)
    }

    // MARK: The list

    public struct Group: Sendable, Equatable, Identifiable {
        public var id: String
        public var label: String
        public var hint: String?
        public var rows: [PowerRatingRow]
    }

    /// The national list under its tiers. Ranked teams below the lowest go under "Others"; teams
    /// that can't be compared nationally go last, apart, never mixed into the order.
    public static func groups(_ teams: [PowerRatingRow], tiers: [PowerRatingResult.Tier]) -> [Group] {
        var groups = tiers.map { Group(id: $0.key, label: $0.label, hint: "\(number($0.min))+", rows: []) }
        var others = Group(id: "others", label: "Others",
                           hint: tiers.map(\.min).min().map { "below \(number($0))" }, rows: [])
        var apart = Group(id: "not_comparable", label: "Not yet comparable nationally",
                          hint: "shown with their conference", rows: [])
        for row in teams {
            if !row.comparableNationally || row.rank == nil {
                apart.rows.append(row)
            } else if let i = groups.firstIndex(where: { $0.id == row.tier }) {
                groups[i].rows.append(row)
            } else {
                others.rows.append(row)
            }
        }
        return (groups + [others, apart]).filter { !$0.rows.isEmpty }
    }

    /// The conference, or the division of a team with no League match yet, marked so it is
    /// never read as a place (SB-2148).
    public static func conferenceLabel(_ conference: String?, registered: String?) -> String {
        if let conference, !conference.isEmpty { return conference }
        if let registered, !registered.isEmpty { return "\(registered) · no League match yet" }
        return "No conference"
    }

    /// "Northeast · 8th · P 14 · 7-2-5".
    public static func rowLine(_ row: PowerRatingRow) -> String {
        [conferenceLabel(row.conference, registered: row.registeredDivision), row.conferenceRank.map(ordinal),
         "P \(row.mp)", "\(row.w)-\(row.d)-\(row.l)"].compactMap { $0 }.joined(separator: " · ")
    }

    public struct Badge: Sendable, Equatable, Identifiable {
        public var id: String
        public var label: String
        public var explanation: String
    }

    /// The badges the app knows; any other is dropped.
    public static func badges(_ keys: [String]) -> [Badge] {
        keys.compactMap { key in
            switch key {
            case "provisional":
                Badge(id: key, label: "Provisional", explanation:
                    "Provisional: fewer than 8 matches rated, so the rating still moves quickly.")
            case "low_cross_conference":
                Badge(id: key, label: "Low cross-conf.", explanation:
                    "Low cross-conference data: fewer than 3 matches against teams outside its conference, "
                    + "so its place against other conferences is less certain.")
            default: nil
            }
        }
    }

    // MARK: A team's details

    /// "37th nationally · 8th in Northeast"; pro academies are placed on their own list.
    public static func places(_ team: PowerRatingTeam) -> String? {
        let national = team.rank.map {
            team.listing == .proAcademy ? "\(ordinal($0)) of the pro academies" : "\(ordinal($0)) nationally"
        }
        let conference = team.conferenceRank.flatMap { place in team.conference.map { "\(ordinal(place)) in \($0)" } }
        let parts = [national, conference].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    public struct Line: Sendable, Equatable {
        public var result: String?
        public var title: String
        public var detail: String
        public var delta: String?
        public var direction: Direction = .flat
        public var after: String?
    }

    private static func score(_ goalsFor: Int?, _ goalsAgainst: Int?) -> String? {
        guard let goalsFor, let goalsAgainst else { return nil }
        return "\(goalsFor)–\(goalsAgainst)"
    }

    private static func pens(_ goalsFor: Int?, _ goalsAgainst: Int?) -> String? {
        guard let goalsFor, let goalsAgainst, goalsFor != goalsAgainst else { return nil }
        return "(\(goalsFor)–\(goalsAgainst) pens)"
    }

    private static func join(_ parts: [String?], _ separator: String) -> String {
        parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: separator)
    }

    /// One of the matches that moved the rating most: "Beat NEFC 3–0", "+24".
    public static func mover(_ m: PowerRatingTeam.Move) -> Line {
        let verb = ["W": "Beat", "D": "Drew with", "L": "Lost to"][m.result] ?? "Played"
        var shootout: String?
        if let pf = m.penaltiesFor, let pa = m.penaltiesAgainst, pf != pa {
            shootout = "\(pf > pa ? "Won" : "Lost") \(pf)–\(pa) on penalties, rated as a draw"
        }
        return Line(title: join(["\(verb) \(m.opponent)", score(m.goalsFor, m.goalsAgainst)], " "),
                    detail: join([matchDay(m.matchDate), shootout,
                                  m.expected.map { "expected to take \(percent($0)) of the points" }], " · "),
                    delta: signed(m.delta), direction: direction(m.delta))
    }

    /// One row of "Every match" (SB-2145).
    public static func ledgerRow(_ m: PowerRatingTeam.Move) -> Line {
        Line(result: m.result,
             title: join([score(m.goalsFor, m.goalsAgainst), "v", m.opponent,
                          pens(m.penaltiesFor, m.penaltiesAgainst)], " "),
             detail: join([matchDay(m.matchDate), m.competition, m.doubled == true ? "×2" : nil,
                           m.opponentRating.map { "opponent \(number($0))" },
                           m.expected.map { "expected \(percent($0))" }], " · "),
             delta: signed(m.delta), direction: direction(m.delta), after: m.ratingAfter.map(number))
    }

    /// A match that moved nothing, with why. No change is shown, never "±0".
    public static func unratedRow(_ m: PowerRatingTeam.Unrated) -> Line {
        Line(result: m.result,
             title: join([score(m.goalsFor, m.goalsAgainst), "v", m.opponent,
                          pens(m.penaltiesFor, m.penaltiesAgainst)], " "),
             detail: join([matchDay(m.matchDate), m.competition, m.reasonText], " · "))
    }

    public struct Totals: Sendable, Equatable {
        public var start: String
        public var count: Int
        public var change: String
        public var direction: Direction
        public var rating: String
    }

    /// Start + every change = the rating now; nil without a start or a rating.
    public static func totals(_ team: PowerRatingTeam) -> Totals? {
        guard let start = team.startRating, let rating = team.rating else { return nil }
        let change = Double(rating - start)
        return Totals(start: number(start), count: (team.deltas ?? []).count, change: signed(change),
                      direction: direction(change), rating: number(rating))
    }

    /// "Average opponent 1,481 — 81st toughest of 119". A conference's rank names the conference.
    public static func schedule(_ sos: PowerRatingTeam.Schedule?, conference: String?) -> String? {
        guard let sos, let rating = sos.rating else { return nil }
        let average = "Average opponent \(number(rating))"
        guard let rank = sos.rank, let of = sos.of else { return average }
        let place = sos.scope == "conference" ? conference.map { " in \($0)" } ?? "" : ""
        return "\(average) — \(ordinal(rank)) toughest of \(of)\(place)"
    }

    /// VoiceOver's version of the rating over time.
    public static func historyLabel(_ history: [PowerRatingTeam.Point]) -> String {
        func point(_ p: PowerRatingTeam.Point) -> String {
            join([number(p.rating), matchDay(p.computedAt)], " on ")
        }
        guard let first = history.first, let last = history.last else { return "" }
        if history.count == 1 { return "Rating \(point(first)), one week rated" }
        return "Rating over \(history.count) weeks, from \(point(first)) to \(point(last))"
    }
}

// MARK: - The formula

/// The update after one match, for the "How it works" screen's worked examples. The backend's
/// run is the rating of record; these constants mirror its `mt_tools/power_rating.py`.
public enum PowerRatingModel {
    public static let start = 1500.0
    public static let homeEdge = 50.0
    public static let k = 30.0
    public static let kProvisional = 60.0
    public static let provisionalMatches = 8
    /// Pro academy squads start this far above `start` (SB-2144).
    public static let proStart: KeyValuePairs = ["U16": 50.0, "U17": 125.0, "U19": 200.0]
    /// Share of a team's distance from `start` kept into next season (SB-2188).
    public static let rolloverCarry = 0.3

    public static func carriedOver(_ rating: Double) -> Double { start + rolloverCarry * (rating - start) }

    /// Share of the points a team is expected to take; a draw counts half.
    public static func expected(_ team: Double, _ opponent: Double, home: Double = 0) -> Double {
        1 / (1 + pow(10, -(team - opponent + home) / 400))
    }

    /// 1 for a draw or a 1-goal margin, 1.5 for 2 goals, 1.75 for 3 or more.
    public static func marginFactor(_ goalDifference: Int) -> Double {
        switch abs(goalDifference) {
        case 0, 1: 1
        case 2: 1.5
        default: 1.75
        }
    }

    public static func change(rating: Double, opponent: Double, home: Double = 0,
                              goalsFor: Int, goalsAgainst: Int) -> Double {
        let difference = goalsFor - goalsAgainst
        let result = difference > 0 ? 1 : difference < 0 ? 0 : 0.5
        return k * marginFactor(difference) * (result - expected(rating, opponent, home: home))
    }
}

// MARK: - API

extension APIClient {
    /// `view` nil lets the API pick: national when the run is comparable nationally.
    public func powerRating(ageGroup: String, listing: PowerRating.Listing = .homegrown,
                            view: PowerRating.ListView? = nil) async throws -> PowerRatingResult {
        try await get("/api/rankings", query: [
            "league": PowerRating.league, "age_group": ageGroup, "view": view?.rawValue,
            "listing": listing == .homegrown ? nil : listing.rawValue,
        ])
    }

    public func powerRatingTeam(id: Int, ageGroup: String) async throws -> PowerRatingTeam {
        try await get("/api/rankings/teams/\(id)", query: ["league": PowerRating.league, "age_group": ageGroup])
    }
}

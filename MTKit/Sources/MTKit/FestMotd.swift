import Foundation

// Tournament Match of the Day — `GET /api/tournaments/{id}/motd` (SB-1975).
// One pick per (tournament, day, age group, stage); backend dao/motd_dao.py.
// Port of the Android FestMotd (SB-1950), itself the web's tournamentMotd.js.

public struct TournamentMotdResponse: Decodable, Sendable, Equatable {
    public var picks: [TournamentMotd]

    public init(picks: [TournamentMotd] = []) {
        self.picks = picks
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // One unreadable pick drops that banner, not the others.
        let lossy = try c.decodeIfPresent([Lossy<TournamentMotd>].self, forKey: .picks) ?? []
        picks = lossy.compactMap(\.value)
    }

    private enum CodingKeys: String, CodingKey { case picks }

    private struct Lossy<T: Decodable>: Decodable {
        var value: T?
        init(from decoder: any Decoder) throws { value = try? T(from: decoder) }
    }
}

public struct TournamentMotd: Decodable, Sendable, Equatable {
    public var matchDate: String?
    public var ageGroupId: Int?
    /// "U16".
    public var ageGroup: String?
    /// Stage key (e.g. `ad_cup`); "" for a match with no round.
    public var stage: String?
    /// "AD Cup"; nil when the pick's stage is not its match's own.
    public var stageLabel: String?
    public var blurb: String?
    /// Nil: never written.
    public var reasons: [MotdReason]?
    /// The match as `GET /api/matches/{id}` returns it.
    public var match: Match

    public init(matchDate: String? = nil, ageGroupId: Int? = nil, ageGroup: String? = nil, stage: String? = nil,
                stageLabel: String? = nil, blurb: String? = nil, reasons: [MotdReason]? = nil, match: Match) {
        self.matchDate = matchDate
        self.ageGroupId = ageGroupId
        self.ageGroup = ageGroup
        self.stage = stage
        self.stageLabel = stageLabel
        self.blurb = blurb
        self.reasons = reasons
        self.match = match
    }

    /// Stable within one day's picks: one per age group and stage.
    public var key: String { "motd-\(ageGroupId.map(String.init) ?? "")-\(stage ?? "")-\(match.id)" }
}

/// A `{text, kind}` object or a bare string; anything else reads as no text
/// rather than failing the pick.
public struct MotdReason: Decodable, Sendable, Equatable {
    public var text: String?

    public init(_ text: String?) {
        self.text = text
    }

    public init(from decoder: any Decoder) throws {
        if let s = try? decoder.singleValueContainer().decode(String.self) {
            text = s
        } else if let c = try? decoder.container(keyedBy: CodingKeys.self) {
            text = try? c.decodeIfPresent(String.self, forKey: .text)
        } else {
            text = nil
        }
    }

    private enum CodingKeys: String, CodingKey { case text }
}

/// The banner follows what is being viewed — the day, the age group, the Stage
/// filter — and never shows another day's, age group's or stage's pick. No pick
/// is no banner.
public enum FestMotd {
    public enum State: Sendable, Equatable { case live, final, upcoming }

    /// A pick's stage key; "" for a match with no round.
    public static func pickStage(_ pick: TournamentMotd) -> String { pick.stage ?? "" }

    /// A pick's age group id; picks from before SB-1750 carry only their match's.
    public static func pickAgeGroupId(_ pick: TournamentMotd) -> Int? { pick.ageGroupId ?? pick.match.ageGroupId }

    /// The picks to show, in API order. `ageGroupId` nil is every age group;
    /// `stage` nil is every stage (one banner per stage picked). No `day` is
    /// nothing: the banner never guesses which day it is.
    public static func picksForView(_ picks: [TournamentMotd], day: String?, ageGroupId: Int? = nil,
                                    stage: String? = nil) -> [TournamentMotd] {
        guard let day, !day.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        return picks.filter { p in
            String((p.matchDate ?? p.match.matchDate).prefix(10)) == day
                && (ageGroupId == nil || pickAgeGroupId(p) == ageGroupId)
                && (stage == nil || pickStage(p) == stage)
        }
    }

    /// The web counts `in_progress` as live too.
    public static func state(_ status: String?) -> State {
        switch status {
        case "live", "in_progress": .live
        case "completed", "forfeit": .final
        default: .upcoming
        }
    }

    /// A real result to show. Asks the status, not just the numbers: an unplayed
    /// match is "vs", never 0–0.
    public static func hasScore(_ status: String?, _ home: Int?, _ away: Int?) -> Bool {
        state(status) != .upcoming && home != nil && away != nil
    }

    /// Closed-strip copy: says there is a pick without giving the fixture away.
    public static func teaser(_ state: State) -> String {
        switch state {
        case .live: "Live — see it"
        case .final: "See the result"
        case .upcoming: "See the pick"
        }
    }

    /// Reason texts, trimmed, blanks dropped.
    public static func reasonTexts(_ reasons: [MotdReason]?) -> [String] {
        (reasons ?? []).compactMap { r in
            guard let t = r.text?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
            return t
        }
    }

    /// Drop the "(Pro Player Pathway)" tails and a "<Stage> MOTD: " prefix: the
    /// banner's header already names the stage.
    public static func tidyCopy(_ text: String?, stageLabel: String = "") -> String {
        var s = replacing(text ?? "", #"\s*\(Pro Player Pathway\)"#)
        if !stageLabel.isEmpty {
            s = replacing(s, "^" + NSRegularExpression.escapedPattern(for: stageLabel) + #"\s+MOTD:\s*"#,
                          caseInsensitive: true)
        }
        s = replacing(s, #"^MOTD:\s*"#, caseInsensitive: true)
        return replacing(s, #"\s+"#, with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let positionLine = #":\s*\d+(?:st|nd|rd|th) of \d+ in "#
    private static let formLine = #"'s last \d+ results:"#

    /// The reasons worth a line: tidied, minus one that only names the slot ("U17
    /// Pro Player Pathway"), and — when the stats panel is drawn — minus table-place
    /// and last-N lines it already shows.
    public static func bannerReasons(_ reasons: [MotdReason]?, ageGroup: String = "", stageLabel: String = "",
                                     tapeShown: Bool = false) -> [String] {
        let slot = "\(ageGroup) \(stageLabel)".trimmingCharacters(in: .whitespaces).lowercased()
        let stage = stageLabel.lowercased()
        return reasonTexts(reasons)
            .map { tidyCopy($0, stageLabel: stageLabel) }
            .filter { !$0.isEmpty && $0.lowercased() != slot && $0.lowercased() != stage }
            .filter { !tapeShown || !(contains($0, positionLine) || contains($0, formLine)) }
    }

    // MARK: The stats panel (web SB-1943)

    /// One team in the panel. Absent is nil, never 0; no form is empty.
    public struct TapeSide: Sendable, Equatable {
        public var conference: String?
        public var position: Int?
        public var tableSize: Int?
        public var record: String?
        public var ppg: String?
        /// Newest first, as the API sends it.
        public var form: [FormEntry]

        public init(conference: String? = nil, position: Int? = nil, tableSize: Int? = nil, record: String? = nil,
                    ppg: String? = nil, form: [FormEntry] = []) {
            self.conference = conference
            self.position = position
            self.tableSize = tableSize
            self.record = record
            self.ppg = ppg
            self.form = form
        }

        var isEmpty: Bool { conference == nil && form.isEmpty }
    }

    public struct Tape: Sendable, Equatable {
        public var home: TapeSide
        public var away: TapeSide

        public init(home: TapeSide, away: TapeSide) {
            self.home = home
            self.away = away
        }
    }

    /// "Homegrown Southeast (Pro Player Pathway)" → "Southeast".
    public static func shortConference(_ name: String?) -> String? {
        var s = replacing(name ?? "", #"\s*\([^)]*\)\s*$"#)
        s = replacing(s, #"^(Homegrown|Academy)\s+"#)
        s = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? nil : s
    }

    /// The table a side is judged in: for a Pro Player Pathway pick the pathway
    /// table, else the league table — whichever has results, so a pro academy's
    /// empty league row never hides its pathway record.
    private static func conference(_ lines: [ConferenceLine]?, stage: String?) -> ConferenceLine? {
        let withResults = (lines ?? []).filter { !$0.noResults && ($0.kind == "league" || $0.kind == "pathway") }
        let order = stage == "pro_player_pathway" ? ["pathway", "league"] : ["league", "pathway"]
        for kind in order {
            if let line = withResults.first(where: { $0.kind == kind }) { return line }
        }
        return nil
    }

    public static func tapeSide(_ side: MatchupSide?, stage: String?) -> TapeSide {
        let dossier = side?.dossier.flatMap { $0.error == nil ? $0 : nil }
        let conf = conference(dossier?.conferences, stage: stage)
        var record: String?
        if let w = conf?.wins, let d = conf?.draws, let l = conf?.losses { record = "\(w)-\(d)-\(l)" }
        let ppg = conf?.ppg.flatMap { $0.isFinite ? String(format: "%.2f", $0) : nil }
        let form = (dossier?.form ?? []).filter { ["W", "D", "L"].contains($0.result) }
        return TapeSide(conference: conf.flatMap { shortConference($0.division?.name) }, position: conf?.position,
                        tableSize: conf?.tableSize, record: record, ppg: ppg, form: Array(form.prefix(5)))
    }

    /// Both sides, or nil when neither has anything to draw.
    public static func tape(_ matchup: Matchup?, stage: String?) -> Tape? {
        guard let matchup else { return nil }
        let home = tapeSide(matchup.home, stage: stage)
        let away = tapeSide(matchup.away, stage: stage)
        return home.isEmpty && away.isEmpty ? nil : Tape(home: home, away: away)
    }

    /// Why the pair stands out, from the tables alone. Nil when either place is
    /// unknown or outside the top three — never a guess.
    public static func tapeHeadline(_ tape: Tape?) -> String? {
        guard let a = tape?.home.position, let b = tape?.away.position else { return nil }
        if a == 1 && b == 1 { return "Both lead their conference" }
        if a <= 3 && b <= 3 { return "Both top 3 in their conference" }
        return nil
    }

    /// "9th of 20 · Northeast"; "9th · Northeast" with no table size.
    public static func rankLine(_ side: TapeSide) -> String? {
        guard let pos = side.position else { return nil }
        let of = side.tableSize.map { " of \($0)" } ?? ""
        let conf = side.conference.map { " · \($0)" } ?? ""
        return "\(ordinal(pos))\(of)\(conf)"
    }

    /// "4-1-2 · 1.86 pts/match"; either half may be missing.
    public static func statsLine(_ side: TapeSide) -> String? {
        let parts = [side.record, side.ppg.map { "\($0) pts/match" }].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// 1st, 2nd, 3rd, 4th … 11th, 12th, 13th … 21st.
    public static func ordinal(_ n: Int) -> String {
        let mod100 = n % 100
        let suffix: String
        if (11...13).contains(mod100) {
            suffix = "th"
        } else {
            switch n % 10 {
            case 1: suffix = "st"
            case 2: suffix = "nd"
            case 3: suffix = "rd"
            default: suffix = "th"
            }
        }
        return "\(n)\(suffix)"
    }

    // MARK: Regex helpers

    private static func replacing(_ s: String, _ pattern: String, with replacement: String = "",
                                  caseInsensitive: Bool = false) -> String {
        s.replacingOccurrences(of: pattern, with: replacement,
                               options: caseInsensitive ? [.regularExpression, .caseInsensitive] : .regularExpression)
    }

    private static func contains(_ s: String, _ pattern: String) -> Bool {
        s.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }
}

extension APIClient {
    /// Match of the Day picks: with `date`, that day's; without, every pick in the
    /// tournament. No pick is `picks: []`, not a 404.
    public func tournamentMotd(tournamentId: Int, date: String? = nil) async throws -> TournamentMotdResponse {
        try await get("/api/tournaments/\(tournamentId)/motd", query: ["date": date])
    }
}

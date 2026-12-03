import Foundation

/// Club Day (SB-1953, SB-1968): every match one club plays at a tournament on one
/// day, across all its age groups and stages. Ported from the web's
/// `utils/clubDay.js`; the view fetches `GET /api/tournaments/{id}/matches
/// ?club_id=&on_date=` and these shape it.
public enum ClubDay {
    /// Which side of a match is the club's. `both`: two of its own teams meet, so
    /// neither gets a W/D/L.
    public enum Side: Sendable, Equatable { case home, away, both }

    public enum Status: Sendable, Equatable { case upcoming, live, final }

    public struct Result: Sendable, Equatable {
        /// "W", "D" or "L"; nil when the club played itself.
        public var letter: String?
        /// From the club's side: "2–1".
        public var score: String
        /// "4–3 pens" when a knockout was settled on penalties.
        public var pens: String?
        public var own: Int
        public var opp: Int
    }

    public struct Row: Sendable, Equatable, Identifiable {
        public var match: TournamentMatch
        public var side: Side
        /// The club's team that played, e.g. "IFA Academy".
        public var team: String?
        public var opponent: String
        public var isHome: Bool
        public var ageGroup: String?
        /// "HG" / "AD", or nil.
        public var league: String?
        public var stage: String?
        /// League badge and stage: "AD Showcase".
        public var stageLine: String?
        public var stageKey: String
        public var status: Status
        /// The score from the club's side once final or live; nil before.
        public var result: Result?

        public var id: Int { match.id }
        /// A match between two of the club's own teams.
        public var isInternal: Bool { side == .both }
    }

    public struct Section: Sendable, Equatable, Identifiable {
        public var key: String
        /// Nil for the single unheaded section of a one-stage day.
        public var label: String?
        public var rows: [Row]
        public var id: String { key }
    }

    public struct Record: Sendable, Equatable {
        public var wins = 0
        public var draws = 0
        public var losses = 0
        public var goalsFor = 0
        public var goalsAgainst = 0
        public var played = 0

        public init() {}

        /// "2W 1D 0L", or nil before any decided match.
        public var line: String? {
            played > 0 ? "\(wins)W \(draws)D \(losses)L" : nil
        }
    }

    /// Rounds where a level score is broken on penalties (the web's SHOOTOUT_ROUNDS).
    /// A group game that went to a shootout is still a draw (SB-1918).
    static let shootoutRounds: Set<String> = [
        "round_of_32", "round_of_16", "quarterfinal", "semifinal", "third_place", "final",
        "consolation", "placement_final",
    ]

    public static func side(_ match: TournamentMatch, clubId: Int) -> Side? {
        let home = match.homeTeamClub?.id == clubId
        let away = match.awayTeamClub?.id == clubId
        switch (home, away) {
        case (true, true): return .both
        case (true, false): return .home
        case (false, true): return .away
        case (false, false): return nil
        }
    }

    /// "Homegrown" → "HG", "Academy" → "AD", anything else nil.
    public static func leagueBadge(_ league: String?) -> String? {
        switch league {
        case "Homegrown": "HG"
        case "Academy": "AD"
        default: nil
        }
    }

    /// One row per club match, in kickoff order; undated kickoffs last, by id.
    public static func rows(_ matches: [TournamentMatch], clubId: Int) -> [Row] {
        let rows = matches.compactMap { row($0, clubId: clubId) }
        return rows.sorted { a, b in
            switch (FestSchedule.kickoffDate(a.match.scheduledKickoff), FestSchedule.kickoffDate(b.match.scheduledKickoff)) {
            case let (x?, y?): x != y ? x < y : a.id < b.id
            case (nil, nil): a.id < b.id
            case (_?, nil): true
            case (nil, _?): false
            }
        }
    }

    static func row(_ m: TournamentMatch, clubId: Int) -> Row? {
        guard let side = side(m, clubId: clubId) else { return nil }
        let isAway = side == .away
        let ours = isAway ? m.awayTeam : m.homeTeam
        let theirs = isAway ? m.homeTeam : m.awayTeam
        let league = leagueBadge(isAway ? m.awayTeamLeague : m.homeTeamLeague)
        let stage = m.stageLabel.nonBlank ?? m.tournamentRound.nonBlank.map(FestSchedule.humanize)
        let stageLine = [league, stage].compactMap { $0 }.joined(separator: " ")
        var result = Self.result(m, home: !isAway)
        if side == .both { result?.letter = nil }
        let status: Status = switch FestSchedule.state(m) {
        case .final where m.hasScore: .final
        case .live: .live
        default: .upcoming
        }
        return Row(match: m, side: side, team: ours.map(\.name).nonBlank, opponent: theirs.map(\.name).nonBlank ?? "TBD",
                   isHome: !isAway, ageGroup: m.ageGroup.map(\.name).nonBlank, league: league, stage: stage,
                   stageLine: stageLine.isEmpty ? nil : stageLine, stageKey: m.stageKey ?? "",
                   status: status, result: status == .upcoming ? nil : result)
    }

    static func result(_ m: TournamentMatch, home: Bool) -> Result? {
        guard let hs = m.homeScore, let aws = m.awayScore else { return nil }
        let (own, opp) = home ? (hs, aws) : (aws, hs)
        let ownPens = home ? m.homePenaltyScore : m.awayPenaltyScore
        let oppPens = home ? m.awayPenaltyScore : m.homePenaltyScore
        var letter = own > opp ? "W" : own < opp ? "L" : "D"
        var pens: String?
        if own == opp, let op = ownPens, let tp = oppPens, shootoutRounds.contains(m.tournamentRound ?? "") {
            pens = "\(op)–\(tp) pens"
            if op != tp { letter = op > tp ? "W" : "L" }
        }
        return Result(letter: letter, score: "\(own)–\(opp)", pens: pens, own: own, opp: opp)
    }

    /// One section per stage, in first-kickoff order, when the day has more than
    /// one stage; else a single unheaded section.
    public static func sections(_ rows: [Row]) -> [Section] {
        var sections: [Section] = []
        for row in rows {
            let key = row.stageKey.isEmpty ? (row.stage ?? "") : row.stageKey
            if let i = sections.firstIndex(where: { $0.key == key }) {
                sections[i].rows.append(row)
            } else {
                sections.append(Section(key: key, label: row.stage ?? "Stage not set", rows: [row]))
            }
        }
        guard sections.count > 1 else { return [Section(key: "all", label: nil, rows: rows)] }
        return sections
    }

    /// W-D-L and goals over the final matches. A match between two of the club's
    /// own teams is left out: it is a win and a loss for the same club.
    public static func record(_ rows: [Row]) -> Record {
        var out = Record()
        for row in rows where row.status == .final && !row.isInternal {
            guard let result = row.result, let letter = result.letter else { continue }
            out.played += 1
            out.goalsFor += result.own
            out.goalsAgainst += result.opp
            switch letter {
            case "W": out.wins += 1
            case "L": out.losses += 1
            default: out.draws += 1
            }
        }
        return out
    }

    /// The right-hand text: "W 2–1" when final, "LIVE 0–0", else `kickoff` or "TBD".
    public static func statusText(_ row: Row, kickoff: String?) -> String {
        switch row.status {
        case .final:
            guard let result = row.result else { return "FT" }
            return [result.letter, result.score, result.pens.map { "(\($0))" }].compactMap { $0 }
                .joined(separator: " ")
        case .live:
            return row.result.map { "LIVE \($0.score)" } ?? "LIVE"
        case .upcoming:
            return kickoff ?? "TBD"
        }
    }

    /// "Thu Dec 10", or the key itself when it is not a date.
    public static func dayLabel(_ key: String) -> String {
        let chip = FestSchedule.dayChip(key)
        return chip.day.isEmpty ? key : "\(chip.weekday) \(chip.month) \(chip.day)"
    }

    /// "No matches for IFA on Thursday, December 10."
    public static func emptyText(club: String, day: String) -> String {
        let long = FestSchedule.formatDayLong(day)
        return "No matches for \(club) on \(long.isEmpty ? day : long)."
    }

    /// The tournament's days, start to end inclusive, as the day steppers walk them.
    /// `day` is always among them, so a day outside the dates still shows. Capped at
    /// 60 days so a bad date range cannot build a long list.
    public static func days(start: String?, end: String?, including day: String) -> [FilterDay] {
        var keys: [String] = []
        if FestSchedule.isDateKey(start), FestSchedule.isDateKey(end), var date = dayFormatter.date(from: start!),
           let last = dayFormatter.date(from: end!) {
            while date <= last && keys.count < 60 {
                keys.append(dayFormatter.string(from: date))
                date = date.addingTimeInterval(86_400)
            }
        }
        if !keys.contains(day) { keys.append(day) }
        return keys.sorted().map { FilterDay(date: $0) }
    }

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")!
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}

import Foundation

/// The large-tournament (MLS NEXT Fest) schedule rules, ported from the Android
/// client's FestSchedule (SB-1884), itself a port of the web's large mode, so all
/// three open on the same day, the same age group and the same slots.
public enum FestSchedule {
    /// Rows per page. MUST equal the backend's default limit (200): only canonical
    /// pages are cached server-side, so any other size is a database read.
    public static let pageSize = 200

    public static func isDateKey(_ s: String?) -> Bool {
        guard let s, s.wholeMatch(of: /\d{4}-\d{2}-\d{2}/) != nil, let date = dayFormatter.date(from: s) else {
            return false
        }
        return dayFormatter.string(from: date) == s  // rejects 2026-02-30
    }

    /// The age group a large tournament opens on: `wanted` when it is listed, else
    /// the first playing on the requested day, else the first with any matches (or
    /// uncounted), else the first. Nil on an empty list.
    public static func pickAgeGroup(_ ageGroups: [FilterAgeGroup], wanted: Int? = nil) -> Int? {
        guard let first = ageGroups.first else { return nil }
        if let wanted, ageGroups.contains(where: { $0.id == wanted }) { return wanted }
        return ageGroups.first { ($0.matchesOnDate ?? 0) > 0 }?.id
            ?? ageGroups.first { $0.matches == nil || $0.matches! > 0 }?.id
            ?? first.id
    }

    /// The day to show: `wanted` when the tournament plays on it, else `today` when it
    /// does, else its first day. Nil when there are no days.
    public static func pickDefaultDay(_ days: [FilterDay]?, today: String?, wanted: String? = nil) -> String? {
        let list = (days ?? []).map(\.date).filter(isDateKey)
        guard let first = list.first else { return nil }
        if let wanted, list.contains(wanted) { return wanted }
        if let today, list.contains(today) { return today }
        return first
    }

    /// The day before (step -1) or after (step 1) `current`; nil at either end, no wrap.
    public static func adjacentDay(_ days: [FilterDay]?, _ current: String?, step: Int) -> String? {
        let list = (days ?? []).map(\.date)
        guard let i = list.firstIndex(where: { $0 == current }), list.indices.contains(i + step) else { return nil }
        return list[i + step]
    }

    public struct DayChip: Sendable, Equatable {
        public var weekday: String
        public var day: String
        public var month: String

        public init(weekday: String, day: String, month: String) {
            self.weekday = weekday
            self.day = day
            self.month = month
        }
    }

    /// "Thu" / "10" / "Dec".
    public static func dayChip(_ key: String) -> DayChip {
        guard isDateKey(key), let date = dayFormatter.date(from: key) else { return DayChip(weekday: "", day: "", month: "") }
        return DayChip(weekday: format(date, "EEE"), day: format(date, "d"), month: format(date, "MMM"))
    }

    /// "Thursday, December 10", or "" for a malformed key.
    public static func formatDayLong(_ key: String?) -> String {
        guard isDateKey(key), let date = dayFormatter.date(from: key!) else { return "" }
        return format(date, "EEEE, MMMM d")
    }

    /// `date` as `YYYY-MM-DD` on the calendar of `zone` (the venue's "today").
    public static func dayKey(_ date: Date, in zone: TimeZone) -> String {
        format(date, "yyyy-MM-dd", zone: zone)
    }

    // MARK: Venue time

    // US states by name and postal code → zone; a state spanning two zones takes the
    // one most of it is in. Mirrors STATE_ZONES on the web.
    private static let stateZones: [String: [String]] = [
        "America/New_York": [
            "connecticut", "ct", "delaware", "de", "district of columbia", "dc", "washington, dc",
            "florida", "fl", "georgia", "ga", "maine", "me", "maryland", "md", "massachusetts", "ma",
            "michigan", "mi", "new hampshire", "nh", "new jersey", "nj", "new york", "ny",
            "north carolina", "nc", "ohio", "oh", "pennsylvania", "pa", "rhode island", "ri",
            "south carolina", "sc", "vermont", "vt", "virginia", "va", "west virginia", "wv",
            "indiana", "in", "kentucky", "ky",
        ],
        "America/Chicago": [
            "alabama", "al", "arkansas", "ar", "illinois", "il", "iowa", "ia", "kansas", "ks",
            "louisiana", "la", "minnesota", "mn", "mississippi", "ms", "missouri", "mo",
            "nebraska", "ne", "north dakota", "nd", "oklahoma", "ok", "south dakota", "sd",
            "tennessee", "tn", "texas", "tx", "wisconsin", "wi",
        ],
        "America/Denver": [
            "colorado", "co", "idaho", "id", "montana", "mt", "new mexico", "nm", "utah", "ut",
            "wyoming", "wy",
        ],
        "America/Phoenix": ["arizona", "az"],
        "America/Los_Angeles": ["california", "ca", "nevada", "nv", "oregon", "or", "washington", "wa"],
    ]

    private static let zoneByState: [String: String] = {
        var map: [String: String] = [:]
        for (zone, names) in stateZones { for name in names { map[name] = zone } }
        return map
    }()

    /// The zone a tournament is played in, read off the state at the end of its
    /// `location` ("Mesa, Arizona" → America/Phoenix). Nil when it does not say;
    /// callers then fall back to the device's zone.
    public static func venueZone(_ location: String?) -> TimeZone? {
        let loc = (location ?? "").trimmingCharacters(in: .whitespaces).lowercased()
        guard !loc.isEmpty else { return nil }
        if let zone = zoneByState[loc] { return TimeZone(identifier: zone) }
        let parts = loc.split(separator: ",", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        for part in parts.reversed() {
            if let zone = zoneByState[part] { return TimeZone(identifier: zone) }
        }
        return nil
    }

    /// A kickoff as an instant, or nil when absent or unreadable. A bare local
    /// timestamp carries no zone: the backend stores UTC.
    public static func kickoffDate(_ iso: String?) -> Date? {
        guard let iso, !iso.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        if let date = MTDate.timestamp(iso) { return date }
        return bareUTC.date(from: iso) ?? bareUTCFractional.date(from: iso)
    }

    /// "8:00 AM" in `zone`, or nil when the kickoff is unknown.
    public static func formatKickoff(_ iso: String?, zone: TimeZone) -> String? {
        kickoffDate(iso).map { format($0, "h:mm a", zone: zone) }
    }

    /// "Times MST (venue)" when the venue's clock differs from the device's at
    /// `date`; nil when they read the same, so no note is needed.
    public static func zoneNote(venue: TimeZone, device: TimeZone = .current, at date: Date = Date()) -> String? {
        guard venue.secondsFromGMT(for: date) != device.secondsFromGMT(for: date) else { return nil }
        return "Times \(zoneAbbreviation(venue, at: date)) (venue)"
    }

    /// "MST" for `zone` at `date`.
    public static func zoneAbbreviation(_ zone: TimeZone, at date: Date = Date()) -> String {
        zone.abbreviation(for: date) ?? zone.identifier
    }

    public struct Slot: Sendable, Equatable, Identifiable {
        public var key: String
        /// Nil for "Time TBD".
        public var label: String?
        public var matches: [TournamentMatch]
        public var id: String { key }
    }

    /// Matches under kickoff time-slot headers, in kickoff order. Matches with no
    /// kickoff collect last under a nil slot ("Time TBD") rather than vanish.
    public static func timeSlots(_ matches: [TournamentMatch], zone: TimeZone) -> [Slot] {
        let formatter = formatter("h:mm a", zone: zone)
        let keyed = matches.map { (match: $0, at: kickoffDate($0.scheduledKickoff)) }
        let sorted = keyed.sorted { a, b in
            switch (a.at, b.at) {
            case let (x?, y?): x != y ? x < y : a.match.id < b.match.id
            case (nil, nil): a.match.id < b.match.id
            case (_?, nil): true
            case (nil, _?): false
            }
        }
        var slots: [Slot] = []
        for entry in sorted {
            let label = entry.at.map(formatter.string(from:))
            if let i = slots.firstIndex(where: { $0.label == label }) {
                slots[i].matches.append(entry.match)
            } else {
                slots.append(Slot(key: label ?? "tbd", label: label, matches: [entry.match]))
            }
        }
        return slots
    }

    public struct Day: Sendable, Equatable, Identifiable {
        /// Nil for undated matches.
        public var date: String?
        public var matches: [TournamentMatch]
        public var id: String { date ?? "tbd" }
    }

    /// Matches by day, undated last (no day strip: an older API or a team's whole schedule).
    public static func byDay(_ matches: [TournamentMatch]) -> [Day] {
        var days: [Day] = []
        for match in matches {
            let date = isDateKey(match.matchDate) ? match.matchDate : nil
            if let i = days.firstIndex(where: { $0.date == date }) {
                days[i].matches.append(match)
            } else {
                days.append(Day(date: date, matches: [match]))
            }
        }
        return days.sorted { ($0.date ?? "~") < ($1.date ?? "~") }
    }

    /// Appends `page` to `loaded`, dropping ids already present: a score landing
    /// between two requests can shift the server's order by a row.
    public static func appendPage(_ loaded: [TournamentMatch], _ page: [TournamentMatch]) -> [TournamentMatch] {
        var seen = Set(loaded.map(\.id))
        return loaded + page.filter { seen.insert($0.id).inserted }
    }

    /// Whether a list holds more than one age group (a club's schedule across its
    /// ages). Matches with no age group don't count either way.
    public static func mixesAgeGroups(_ matches: [TournamentMatch]) -> Bool {
        Set(matches.compactMap { $0.ageGroup?.id }).count > 1
    }

    /// "Showing 200 of 412 matches", or nil when everything is shown.
    public static func showingLabel(loaded: Int, total: Int) -> String? {
        loaded < total ? "Showing \(loaded) of \(total) matches" : nil
    }

    // MARK: A match on a card

    public enum State: Sendable, Equatable { case scheduled, live, final, other }

    public static func state(_ m: TournamentMatch) -> State {
        switch m.matchStatus?.rawValue.lowercased() {
        case "live", "in_progress": .live
        case "completed", "forfeit", "played": .final
        case nil, "", "scheduled", "tbd": .scheduled
        default: .other
        }
    }

    /// "2–1", "1–1 (4–3 pens)", or nil when there is no score pair.
    public static func scoreLine(_ m: TournamentMatch) -> String? {
        guard let h = m.homeScore, let a = m.awayScore else { return nil }
        let pens = m.hasPenalties ? " (\(m.homePenaltyScore!)–\(m.awayPenaltyScore!) pens)" : ""
        return "\(h)–\(a)\(pens)"
    }

    /// The stage line under a card: "Showcase · Group 17", "Round of 16". Falls back
    /// to the stored group / round when an older API sends no stage.
    public static func stageLine(_ m: TournamentMatch) -> String? {
        let stage = m.stageLabel.nonBlank ?? m.tournamentRound.nonBlank.map(humanize)
        let group = m.stageGroup.nonBlank ?? (m.stageLabel == nil ? m.tournamentGroup.nonBlank : nil)
        var parts: [String] = []
        for part in [stage, group].compactMap({ $0 }) where !parts.contains(part) { parts.append(part) }
        let line = parts.joined(separator: " · ")
        return line.trimmingCharacters(in: .whitespaces).isEmpty ? nil : line
    }

    /// `round_of_16` → "Round of 16" (the backend humanizes keys the same way).
    public static func humanize(_ key: String) -> String {
        let words = key.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "_").map(String.init)
        return words.enumerated().map { i, w in
            i > 0 && smallWords.contains(w) ? w : w.prefix(1).uppercased() + w.dropFirst()
        }.joined(separator: " ")
    }

    private static let smallWords: Set<String> = ["of", "and", "the", "a", "an", "in", "on"]

    // MARK: Formatting

    private static let utc = TimeZone(identifier: "UTC")!

    private static let dayFormatter = formatter("yyyy-MM-dd", zone: utc)
    private static let bareUTC = formatter("yyyy-MM-dd'T'HH:mm:ss", zone: utc)
    private static let bareUTCFractional = formatter("yyyy-MM-dd'T'HH:mm:ss.SSSSSS", zone: utc)

    private static func formatter(_ pattern: String, zone: TimeZone) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = zone
        formatter.dateFormat = pattern
        return formatter
    }

    private static func format(_ date: Date, _ pattern: String, zone: TimeZone = utc) -> String {
        formatter(pattern, zone: zone).string(from: date)
    }
}

extension Optional where Wrapped == String {
    /// The string, unless nil or blank.
    var nonBlank: String? {
        guard let self, !self.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return self
    }
}

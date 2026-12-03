import Foundation

/// Tournament announcements (SB-1977, web SB-1797 / SB-1973): an admin sets up to
/// five one-line messages on a tournament; the app shows one of them, and the Cups
/// tab counts tournaments whose announcement this device has not seen.
public enum Announcements {
    /// Seen keys kept; the oldest fall off.
    public static let maxSeen = 100

    /// The non-blank lines, trimmed. Blank is absent, never placeholder.
    public static func lines(_ text: String?) -> [String] {
        (text ?? "").split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// The one line to show for a draw in [0, 1), or nil. One draw serves every
    /// announcement on screen, so a line stays put while the app runs.
    public static func pick(_ text: String?, seed: Double) -> String? {
        let all = lines(text)
        guard !all.isEmpty else { return nil }
        let index = Int(seed * Double(all.count))
        return all[min(max(index, 0), all.count - 1)]
    }

    /// djb2 over UTF-16 code units, base 36: the web's `hashText`, so keys match.
    /// Change detection only, not security.
    public static func hash(_ text: String) -> String {
        var h: Int32 = 5381
        for unit in text.utf16 { h = (h &<< 5) &+ h &+ Int32(unit) }
        return String(UInt32(bitPattern: h), radix: 36)
    }

    /// `<id>:<hash of every line>`: editing any line is news again. Nil with no lines.
    public static func key(_ tournament: TournamentSummary) -> String? {
        let text = lines(tournament.announcement).joined(separator: "\n")
        return text.isEmpty ? nil : "\(tournament.id):\(hash(text))"
    }

    /// Keys of active tournaments' announcements.
    public static func currentKeys(_ tournaments: [TournamentSummary]) -> [String] {
        tournaments.filter { $0.isActive != false }.compactMap(key)
    }

    /// How many current announcements are not in `seen`.
    public static func unseenCount(_ tournaments: [TournamentSummary], seen: [String]) -> Int {
        let seenSet = Set(seen)
        return currentKeys(tournaments).filter { !seenSet.contains($0) }.count
    }

    /// `seen` with every current key added last, capped at `maxSeen`.
    public static func markSeen(_ seen: [String], current: [String]) -> [String] {
        guard !current.isEmpty else { return seen }
        let merged = seen.filter { !current.contains($0) } + current
        return Array(merged.suffix(maxSeen))
    }
}

import Foundation

/// Team search inside a large tournament, ported from the Android client's
/// FestTeams (SB-1886), which mirrors the web's TournamentTeamSearch.
public enum FestTeams {
    /// The server answers `[]` under two characters; don't ask.
    public static let minQuery = 2

    public static let limit = 20

    /// Wait this long after the last keystroke before searching.
    public static let debounce: Duration = .milliseconds(300)

    /// The query to send, or nil when it is too short to search.
    public static func query(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count >= minQuery ? trimmed : nil
    }

    /// "Intercontinental Football Academy · U15, U16 · Homegrown".
    public static func subtitle(_ t: TournamentTeam) -> String {
        let club = t.clubName.nonBlank.flatMap { $0 == t.name ? nil : $0 }
        let ages = t.ageGroups.map(\.name).joined(separator: ", ")
        let parts: [String?] = [club, ages.trimmingCharacters(in: .whitespaces).isEmpty ? nil : ages,
                                t.leagueKnown ? t.league : nil]
        return parts.compactMap { $0 }.joined(separator: " · ")
    }

    /// The team-mode chip: "IFA U15".
    public static func chipLabel(_ t: TournamentTeam) -> String {
        let ages = t.ageGroups.map(\.name).joined(separator: "/")
        return ages.isEmpty || t.name.contains(ages) ? t.name : "\(t.name) \(ages)"
    }

    /// The ages a picked team's schedule can be narrowed to: the ages search said it
    /// plays, plus any seen on its loaded matches, youngest first. Fewer than two
    /// means there is nothing to choose: no chips.
    public static func ageOptions(_ t: TournamentTeam, matches: [TournamentMatch] = []) -> [AgeGroup] {
        var seen = Set<Int>()
        let ages = (t.ageGroups + matches.compactMap(\.ageGroup))
            .filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty && seen.insert($0.id).inserted }
        return ages.sorted { (ageNumber($0.name) ?? .max, $0.name) < (ageNumber($1.name) ?? .max, $1.name) }
    }

    private static func ageNumber(_ name: String) -> Int? {
        name.firstMatch(of: /\d+/).flatMap { Int($0.output) }
    }
}

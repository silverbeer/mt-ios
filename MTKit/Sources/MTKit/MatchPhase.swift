import Foundation

/// What a scheduled/TBD match is, for its label (web SB-1958, `unresolvedPhase`).
/// The stored status stays the scraper's; this reads it with the kickoff time and
/// the score, so a match never sits on a raw "TBD" once it has started.
public enum MatchPhase: Sendable, Equatable {
    /// A score is posted, whatever the status says.
    case final
    /// Before kickoff, or no kickoff time known.
    case scheduled
    /// Kicked off under two hours ago, no score.
    case inProgress
    /// Over two hours since kickoff, same day, no score.
    case awaitingScore
    /// The match day has passed with no score.
    case notReported

    /// Youth matches run 80–90 minutes plus half time; two hours covers a late start.
    public static let awaitingScoreAfter: TimeInterval = 2 * 60 * 60

    /// Nil for a match whose status already says what it is (live, completed,
    /// forfeit, postponed, cancelled). A missing status reads as scheduled.
    /// `zone` decides which calendar day "today" is: the venue's for a tournament.
    public static func unresolved(status: MatchStatus?, matchDate: String?, kickoff: String?,
                                  homeScore: Int?, awayScore: Int?, now: Date = Date(),
                                  zone: TimeZone = .current) -> MatchPhase? {
        switch status ?? .scheduled {
        case .scheduled, .tbd: break
        default: return nil
        }
        if homeScore != nil && awayScore != nil { return .final }
        if let day = matchDate?.prefix(10), day.count == 10, day < dayKey(now, zone: zone) { return .notReported }
        guard let start = FestSchedule.kickoffDate(kickoff) else { return .scheduled }
        if now < start { return .scheduled }
        return now < start.addingTimeInterval(awaitingScoreAfter) ? .inProgress : .awaitingScore
    }

    /// The label for a phase that replaces the kickoff time; nil for `.scheduled`,
    /// which shows the kickoff time instead.
    public var label: String? {
        switch self {
        case .final: "FT"
        case .scheduled: nil
        case .inProgress: "In Progress"
        case .awaitingScore: "Awaiting score"
        case .notReported: "Not reported"
        }
    }

    private static func dayKey(_ date: Date, zone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}

extension TournamentMatch {
    public func phase(now: Date = Date(), zone: TimeZone = .current) -> MatchPhase? {
        MatchPhase.unresolved(status: matchStatus, matchDate: matchDate, kickoff: scheduledKickoff,
                              homeScore: homeScore, awayScore: awayScore, now: now, zone: zone)
    }
}

extension Match {
    public func phase(now: Date = Date(), zone: TimeZone = .current) -> MatchPhase? {
        MatchPhase.unresolved(status: matchStatus, matchDate: matchDate, kickoff: scheduledKickoff,
                              homeScore: homeScore, awayScore: awayScore, now: now, zone: zone)
    }
}

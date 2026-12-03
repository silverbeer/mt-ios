import Foundation
import Testing
@testable import MTKit

private let utc = TimeZone(identifier: "UTC")!
private let kickoff = "2026-12-05T15:00:00Z"

private func at(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }

private func phase(_ status: MatchStatus? = .scheduled, date: String? = "2026-12-05", kickoff: String? = kickoff,
                   home: Int? = nil, away: Int? = nil, now: String) -> MatchPhase? {
    MatchPhase.unresolved(status: status, matchDate: date, kickoff: kickoff, homeScore: home, awayScore: away,
                          now: at(now), zone: utc)
}

@Suite struct MatchPhaseTests {
    @Test func beforeKickoffIsScheduled() {
        #expect(phase(now: "2026-12-05T14:59:00Z") == .scheduled)
        #expect(phase(kickoff: nil, now: "2026-12-05T18:00:00Z") == .scheduled)
        #expect(phase(.scheduled, date: nil, kickoff: nil, now: "2026-12-05T18:00:00Z") == .scheduled)
    }

    @Test func inProgressForTwoHoursThenAwaitingScore() {
        #expect(phase(now: "2026-12-05T15:00:00Z") == .inProgress)
        #expect(phase(.tbd, now: "2026-12-05T16:59:00Z") == .inProgress)
        #expect(phase(now: "2026-12-05T17:00:00Z") == .awaitingScore)
        #expect(phase(nil, now: "2026-12-05T23:59:00Z") == .awaitingScore)
    }

    @Test func aScoreIsFinalWhateverTheStatus() {
        #expect(phase(home: 2, away: 1, now: "2026-12-05T14:00:00Z") == .final)
        #expect(phase(home: 2, now: "2026-12-05T16:00:00Z") == .inProgress)
    }

    @Test func aPassedDayWithNoScoreIsNotReported() {
        #expect(phase(now: "2026-12-06T00:01:00Z") == .notReported)
        #expect(phase(kickoff: nil, now: "2026-12-07T10:00:00Z") == .notReported)
    }

    @Test func venueZoneDecidesToday() {
        // 03:00 UTC on the 6th is still the 5th in Denver: the match is awaiting, not unreported.
        let denver = TimeZone(identifier: "America/Denver")!
        #expect(MatchPhase.unresolved(status: .scheduled, matchDate: "2026-12-05", kickoff: kickoff,
                                      homeScore: nil, awayScore: nil, now: at("2026-12-06T03:00:00Z"),
                                      zone: denver) == .awaitingScore)
    }

    @Test func settledStatusesKeepTheirOwnLabel() {
        for status: MatchStatus in [.live, .completed, .forfeit, .postponed, .cancelled] {
            #expect(phase(status, now: "2026-12-05T16:00:00Z") == nil)
        }
    }

    @Test func labels() {
        #expect(MatchPhase.scheduled.label == nil)
        #expect(MatchPhase.inProgress.label == "In Progress")
        #expect(MatchPhase.awaitingScore.label == "Awaiting score")
        #expect(MatchPhase.notReported.label == "Not reported")
        #expect(MatchPhase.final.label == "FT")
    }
}

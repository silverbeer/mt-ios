import Foundation
import Testing
@testable import MTKit

private let signedIn = AuthTokens(accessToken: "a", refreshToken: "r")
private let ifa = TournamentTeamRef(id: 44, name: "IFA")
private let cedar = TournamentTeamRef(id: 9, name: "Cedar Stars")

// A scraped row, as the web spec builds it: no scores until the result is in.
private func match(_ id: Int, age: String = "U15",
                   home: TournamentTeamRef = TournamentTeamRef(id: 1, name: "IFA"),
                   away: TournamentTeamRef = TournamentTeamRef(id: 2, name: "Cedar Stars"),
                   homeClub: TournamentTeamRef? = ifa, awayClub: TournamentTeamRef? = cedar,
                   kickoff: String? = "2026-12-02T16:00:00Z", status: MatchStatus = .scheduled,
                   score: (Int, Int)? = nil, round: String = "group_stage",
                   stageKey: String = "showcase", stageLabel: String = "Showcase",
                   homeLeague: String? = nil, awayLeague: String? = nil) -> TournamentMatch {
    TournamentMatch(id: id, matchDate: "2026-12-02", scheduledKickoff: kickoff, matchStatus: status,
                    homeScore: score?.0, awayScore: score?.1, tournamentRound: round,
                    ageGroup: AgeGroup(id: 1, name: age), homeTeam: home, awayTeam: away,
                    stageKey: stageKey, stageLabel: stageLabel, homeTeamClub: homeClub, awayTeamClub: awayClub,
                    homeTeamLeague: homeLeague, awayTeamLeague: awayLeague)
}

@Suite struct ClubDayTests {
    @Test func findsTheClubOnEitherSideOrBoth() {
        #expect(ClubDay.side(match(1), clubId: 44) == .home)
        #expect(ClubDay.side(match(1, homeClub: cedar, awayClub: ifa), clubId: 44) == .away)
        #expect(ClubDay.side(match(1, awayClub: ifa), clubId: 44) == .both)
        #expect(ClubDay.side(match(1), clubId: 99) == nil)
        #expect(ClubDay.side(match(1, homeClub: nil, awayClub: nil), clubId: 44) == nil)
    }

    @Test func ordersByKickoffAcrossAgesWithTheClubsTeamAndOpponent() {
        let rows = ClubDay.rows([
            match(1, age: "U17", kickoff: "2026-12-02T18:00:00Z"),
            match(2, age: "U13", home: TournamentTeamRef(id: 5, name: "Rival"),
                  away: TournamentTeamRef(id: 3, name: "IFA U13"), homeClub: cedar, awayClub: ifa,
                  kickoff: "2026-12-02T15:00:00Z"),
            match(3, kickoff: "2026-12-02T15:00:00Z", stageKey: "x").withClub(nil),
        ], clubId: 44)
        #expect(rows.map(\.ageGroup) == ["U13", "U17"])
        #expect(rows[0].team == "IFA U13")
        #expect(rows[0].opponent == "Rival")
        #expect(!rows[0].isHome)
        #expect(rows[0].stage == "Showcase")
        #expect(rows[1].isHome)
    }

    @Test func undatedKickoffsGoLast() {
        let rows = ClubDay.rows([match(1, kickoff: nil), match(2, kickoff: "2026-12-02T20:00:00Z"),
                                 match(3, kickoff: "garbage")], clubId: 44)
        #expect(rows.map(\.id) == [2, 1, 3])
    }

    @Test func scheduledMatchHasNoResultNeverNilNil() {
        let row = ClubDay.rows([match(1)], clubId: 44)[0]
        #expect(row.status == .upcoming)
        #expect(row.result == nil)
        #expect(ClubDay.statusText(row, kickoff: "9:00 AM") == "9:00 AM")
        #expect(ClubDay.statusText(row, kickoff: nil) == "TBD")
    }

    @Test func finalIsAResultFromTheClubSideLiveIsNot() {
        let rows = ClubDay.rows([
            match(1, home: TournamentTeamRef(id: 5, name: "R"), away: TournamentTeamRef(id: 3, name: "IFA"),
                  homeClub: cedar, awayClub: ifa, kickoff: "2026-12-02T15:00:00Z", status: .completed,
                  score: (1, 2)),
            match(2, kickoff: "2026-12-02T17:00:00Z", status: .live, score: (0, 0)),
        ], clubId: 44)
        #expect(rows[0].status == .final)
        #expect(rows[0].result?.letter == "W")
        #expect(rows[0].result?.score == "2–1")
        #expect(ClubDay.statusText(rows[0], kickoff: nil) == "W 2–1")
        #expect(rows[1].status == .live)
        #expect(ClubDay.statusText(rows[1], kickoff: "9:00 AM") == "LIVE 0–0")
        #expect(ClubDay.record(rows).played == 1)
    }

    @Test func completedWithoutAScoreIsNotFinal() {
        let row = ClubDay.rows([match(1, status: .completed)], clubId: 44)[0]
        #expect(row.status == .upcoming)
        #expect(row.result == nil)
    }

    @Test func knockoutShootoutDecidesTheLetterGroupShootoutIsADraw() {
        var knockout = match(1, status: .completed, score: (1, 1), round: "quarterfinal")
        knockout.homePenaltyScore = 3
        knockout.awayPenaltyScore = 4
        var group = knockout
        group.id = 2
        group.tournamentRound = "group_stage"
        let rows = ClubDay.rows([knockout, group], clubId: 44)
        #expect(rows[0].result?.letter == "L")
        #expect(rows[0].result?.pens == "3–4 pens")
        #expect(ClubDay.statusText(rows[0], kickoff: nil) == "L 1–1 (3–4 pens)")
        #expect(rows[1].result?.letter == "D")
        #expect(rows[1].result?.pens == nil)
    }

    @Test func clubVersusItselfHasAScoreButNoLetterAndNoRecord() {
        let rows = ClubDay.rows([match(1, awayClub: ifa, status: .completed, score: (3, 1))], clubId: 44)
        #expect(rows[0].isInternal)
        #expect(rows[0].opponent == "Cedar Stars")
        #expect(rows[0].result?.letter == nil)
        #expect(ClubDay.statusText(rows[0], kickoff: nil) == "3–1")
        #expect(ClubDay.record(rows).played == 0)
        #expect(ClubDay.record(rows).line == nil)
    }

    @Test func recordCountsDecidedMatchesAndGoals() {
        let rows = ClubDay.rows([
            match(1, status: .completed, score: (2, 0)),
            match(2, status: .completed, score: (1, 1)),
            match(3, status: .forfeit, score: (0, 3)),
            match(4, status: .live, score: (5, 0)),
            match(5),
        ], clubId: 44)
        let record = ClubDay.record(rows)
        #expect(record.played == 3)
        #expect((record.wins, record.draws, record.losses) == (1, 1, 1))
        #expect((record.goalsFor, record.goalsAgainst) == (3, 4))
        #expect(record.line == "1W 1D 1L")
    }

    @Test func oneUnheadedSectionForAOneStageDay() {
        let sections = ClubDay.sections(ClubDay.rows([match(1), match(2)], clubId: 44))
        #expect(sections.count == 1)
        #expect(sections[0].label == nil)
        #expect(sections[0].rows.count == 2)
        #expect(ClubDay.sections([]).count == 1)
    }

    @Test func aHeaderPerStageInFirstKickoffOrder() {
        let rows = ClubDay.rows([
            match(1, kickoff: "2026-12-02T19:00:00Z", stageKey: "ad_cup", stageLabel: "AD Cup"),
            match(2, kickoff: "2026-12-02T15:00:00Z"),
            match(3, kickoff: "2026-12-02T16:00:00Z", stageKey: "ga_cup_qualifier", stageLabel: "GA Cup Qualifier"),
        ], clubId: 44)
        #expect(ClubDay.sections(rows).map(\.label) == ["Showcase", "GA Cup Qualifier", "AD Cup"])
    }

    // SB-1968: IFA fields three U17 teams at Fest, each in its own league's showcase.
    @Test func eachRowSaysWhichTeamAndWhichLeague() {
        let day = [
            match(1, home: TournamentTeamRef(id: 10, name: "IFA"), homeLeague: "Homegrown", awayLeague: "Homegrown"),
            match(2, home: TournamentTeamRef(id: 20, name: "Queen City Mutiny FC Academy"),
                  away: TournamentTeamRef(id: 11, name: "IFA Academy"), homeClub: cedar, awayClub: ifa,
                  kickoff: "2026-12-02T17:00:00Z", homeLeague: "Homegrown", awayLeague: "Academy"),
            match(3, home: TournamentTeamRef(id: 12, name: "IFA West"), kickoff: "2026-12-02T18:00:00Z",
                  homeLeague: "Academy"),
            match(4, kickoff: "2026-12-02T19:00:00Z"),
        ]
        let rows = ClubDay.rows(day, clubId: 44)
        #expect(rows.map(\.team) == ["IFA", "IFA Academy", "IFA West", "IFA"])
        #expect(rows.map(\.league) == ["HG", "AD", "AD", nil])
        #expect(rows.map(\.stageLine) == ["HG Showcase", "AD Showcase", "AD Showcase", "Showcase"])
    }

    @Test func leagueBadge() {
        #expect(ClubDay.leagueBadge("Homegrown") == "HG")
        #expect(ClubDay.leagueBadge("Academy") == "AD")
        #expect(ClubDay.leagueBadge("Flex") == nil)
        #expect(ClubDay.leagueBadge(nil) == nil)
    }

    @Test func stageFallsBackToTheRound() {
        var m = match(1, round: "round_of_16")
        m.stageLabel = nil
        m.stageKey = nil
        let row = ClubDay.rows([m], clubId: 44)[0]
        #expect(row.stage == "Round of 16")
        #expect(row.stageKey == "")
    }

    @Test func daysWalkTheTournamentAndAlwaysHoldTheDay() {
        let days = ClubDay.days(start: "2026-12-01", end: "2026-12-03", including: "2026-12-02").map(\.date)
        #expect(days == ["2026-12-01", "2026-12-02", "2026-12-03"])
        #expect(ClubDay.days(start: "2026-12-01", end: "2026-12-02", including: "2026-12-09").map(\.date)
            == ["2026-12-01", "2026-12-02", "2026-12-09"])
        #expect(ClubDay.days(start: nil, end: nil, including: "2026-12-02").map(\.date) == ["2026-12-02"])
        #expect(ClubDay.days(start: "2026-12-05", end: "2026-12-01", including: "2026-12-02").map(\.date)
            == ["2026-12-02"])
        #expect(ClubDay.days(start: "2026-01-01", end: "2026-12-31", including: "2026-01-01").count == 60)
    }

    @Test func labels() {
        #expect(ClubDay.dayLabel("2026-12-13") == "Sun Dec 13")
        #expect(ClubDay.dayLabel("nope") == "nope")
        #expect(ClubDay.emptyText(club: "IFA", day: "2026-12-02") == "No matches for IFA on Wednesday, December 2.")
    }

    @Test func decodesClubsAndLeagues() throws {
        let m = try JSONDecoder.mt.decode(TournamentMatch.self, from: json(#"""
        {"id": 7, "home_team": {"id": 1, "name": "IFA"}, "away_team": {"id": 2, "name": "Cedar"},
         "home_team_club": {"id": 44, "name": "IFA", "logo_url": "x"}, "away_team_club": null,
         "home_team_league": "Homegrown", "away_team_league": null}
        """#))
        #expect(m.homeTeamClub == TournamentTeamRef(id: 44, name: "IFA"))
        #expect(m.awayTeamClub == nil)
        #expect(m.homeTeamLeague == "Homegrown")
        #expect(m.awayTeamLeague == nil)
        let bare = try JSONDecoder.mt.decode(TournamentMatch.self, from: json(#"{"id": 8}"#))
        #expect(bare.homeTeamClub == nil)
    }

    @Test func clientAsksForTheClubsDay() async throws {
        let recorder = Recorder()
        let client = StubURLProtocol.client(tokens: InMemoryTokenStore(signedIn)) { request in
            recorder.record(request)
            return (200, json(#"{"matches": [], "total": 0}"#))
        }
        _ = try await client.tournamentMatches(id: 4, onDate: "2026-12-02", limit: 200, clubId: 44)
        #expect(recorder.requests.first?.url?.path == "/api/tournaments/4/matches")
        #expect(recorder.requests.first?.url?.query == "club_id=44&limit=200&on_date=2026-12-02")
    }
}

private extension TournamentMatch {
    func withClub(_ club: TournamentTeamRef?) -> TournamentMatch {
        var copy = self
        copy.homeTeamClub = club
        copy.awayTeamClub = club
        return copy
    }
}

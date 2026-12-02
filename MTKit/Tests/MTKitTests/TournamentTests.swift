import Foundation
import Testing
@testable import MTKit

private let signedIn = AuthTokens(accessToken: "a", refreshToken: "r")

private func match(_ id: Int, _ home: Int, _ away: Int, _ hs: Int?, _ aws: Int?,
                   status: MatchStatus = .completed, group: String? = "A",
                   round: String? = nil, order: Int? = nil, date: String? = "2026-12-05") -> TournamentMatch {
    TournamentMatch(id: id, matchDate: date, matchStatus: status, homeScore: hs, awayScore: aws,
                    tournamentGroup: group, tournamentRound: round, tournamentRoundOrder: order,
                    homeTeam: TournamentTeamRef(id: home, name: "T\(home)"),
                    awayTeam: TournamentTeamRef(id: away, name: "T\(away)"))
}

@Suite struct TournamentTests {
    @Test func decodesSummaryWithDefaults() throws {
        let data = json("""
        [{"id": 4, "name": "Winter Cup", "season_id": 2, "start_date": "2026-12-05", "end_date": "2026-12-07",
          "location": "Lakewood", "age_groups": [{"id": 1, "name": "U14"}], "match_count": 412, "logo_url": null},
         {"id": 5}]
        """)
        let list = try JSONDecoder.mt.decode([TournamentSummary].self, from: data)
        #expect(list[0].ageGroups.map(\.name) == ["U14"])
        #expect(list[0].isLarge)
        #expect(list[0].dateRange == "2026-12-05 – 2026-12-07")
        #expect(list[1].name == "")
        #expect(list[1].matchCount == 0)
        #expect(!list[1].isLarge)
        #expect(list[1].dateRange == nil)
    }

    @Test func decodesDetailMatches() throws {
        let data = json("""
        {"id": 4, "name": "Winter Cup", "matches": [
          {"id": 9, "match_date": "2026-12-05", "match_status": "completed", "home_score": 2, "away_score": 2,
           "home_penalty_score": 4, "away_penalty_score": 3, "tournament_round": "Final", "tournament_round_order": 3,
           "age_group": {"id": 1, "name": "U14"}, "home_team": {"id": 1, "name": "Blues"}, "away_team": {"id": 2},
           "home_team_club": {"id": 7, "name": "Blues FC"}, "stage_key": "knockout", "location": "Pitch 3"}]}
        """)
        let detail = try JSONDecoder.mt.decode(TournamentDetail.self, from: data)
        let m = try #require(detail.matches.first)
        #expect(m.hasPenalties)
        #expect(m.awayTeam?.name == "")
        #expect(m.location == "Pitch 3")
        #expect(detail.ageGroups.isEmpty)
    }

    @Test func standingsUseThreeOneZeroThenGoalDifferenceThenGoalsFor() {
        let rows = TournamentStandings.compute([
            match(1, 1, 2, 3, 0),       // T1 beat T2
            match(2, 3, 4, 1, 1),       // draw
            match(3, 2, 3, 2, 0),       // T2 beat T3
            match(4, 1, 4, 0, 0, status: .forfeit),
            match(5, 4, 2, nil, nil, status: .scheduled),
            match(6, 1, 3, 5, 0, status: .live),  // live does not count yet
        ])
        #expect(rows.map(\.teamId) == [1, 2, 4, 3])
        #expect(rows[0].points == 4)
        #expect(rows[0].played == 2)
        #expect(rows[1].goalDifference == -1)
        #expect(rows[2].points == 2)
    }

    @Test func standingsBreakFullTiesByName() {
        let rows = TournamentStandings.compute([match(1, 2, 1, 1, 1)])
        #expect(rows.map(\.teamName) == ["T1", "T2"])
    }

    @Test func layoutPutsGroupsThenRoundsInOrderThenRest() {
        let layout = TournamentLayout([
            match(1, 1, 2, nil, nil, status: .scheduled, group: nil, round: "Final", order: 3),
            match(2, 1, 2, 1, 0, group: "B"),
            match(3, 1, 2, 1, 0, group: "A"),
            match(4, 1, 2, nil, nil, status: .scheduled, group: nil, round: "Semi-final", order: 2),
            match(5, 3, 4, nil, nil, status: .scheduled, group: nil, round: "Semi-final", order: 2, date: "2026-12-04"),
            match(6, 1, 2, nil, nil, status: .scheduled, group: nil),
        ])
        #expect(layout.sections.map(\.title) == ["Group A", "Group B", "Semi-final", "Final", "Matches"])
        #expect(layout.sections[0].standings.count == 2)
        #expect(layout.sections[2].standings.isEmpty)
        #expect(layout.sections[2].matches.map(\.id) == [5, 4])
    }

    @Test func seasonPickPrefersCurrentThenNewest() {
        let a = Season(id: 1, name: "2025-26", startDate: "2025-08-01")
        let b = Season(id: 2, name: "2026-27", startDate: "2026-08-01")
        #expect(SeasonPick.current([a, b])?.id == 2)
        #expect(SeasonPick.current([b, Season(id: 1, name: "x", isCurrent: true)])?.id == 1)
        #expect(SeasonPick.current([]) == nil)
    }

    @Test func clientRequestsTournamentsForSeason() async throws {
        let recorder = Recorder()
        let client = StubURLProtocol.client(tokens: InMemoryTokenStore(signedIn)) { request in
            recorder.record(request)
            return (200, json(#"[{"id": 4, "name": "Winter Cup"}]"#))
        }
        let list = try await client.tournaments(seasonId: 3)
        #expect(list.map(\.id) == [4])
        let request = try #require(recorder.requests.first)
        #expect(request.url?.path == "/api/tournaments")
        #expect(request.url?.query == "season_id=3")
    }
}

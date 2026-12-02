import Foundation
import Testing
@testable import MTKit

private func row(_ rank: Int?, _ id: Int = 1, value: Double? = nil, w: Int? = nil, d: Int? = nil, l: Int? = nil,
                 proGames: Int? = nil, club: String? = nil, conference: String? = nil,
                 noConference: Bool = false, gp: Int? = nil) -> LeaderRow {
    LeaderRow(rank: rank, team: LeaderTeam(id: id, name: "Team \(id)", clubName: club), conference: conference,
              noConference: noConference, gp: gp, w: w, d: d, l: l, value: value, proGames: proGames)
}

@Suite struct RankingsTests {
    @Test func decodesResultWithDefaults() throws {
        let data = json("""
        {"league": "Homegrown", "age_group": {"id": 3, "name": "U15"}, "season": {"id": 9, "name": "2026-27"},
         "boards": [{"key": "ppg", "title": "Points per game", "variant": "per_game",
           "rows": [{"rank": 1, "team": {"id": 7, "name": "Blues", "club_name": "Blues FC"},
                     "club_logo_url": null, "conference": "Northeast", "gp": 9, "value": 2.444}]}],
         "unranked": [{"rank": null, "team": {"id": 8}, "no_conference": true}],
         "unranked_count": 4, "coverage": {"teams": 84, "conferences": 8, "min_gp": 6, "note": "How"}}
        """)
        let r = try JSONDecoder.mt.decode(LeaderboardsResult.self, from: data)
        #expect(r.boards?.first?.rows.first?.team.clubName == "Blues FC")
        #expect(r.unranked?.first?.noConference == true)
        #expect(r.unranked?.first?.team.name == "")
        #expect(r.coverage?.minGp == 6)

        let bare = try JSONDecoder.mt.decode(LeaderboardsResult.self, from: json(#"{"reason": "No matches"}"#))
        #expect(bare.unrankedCount == 0)
        #expect(Rankings.isEmpty(bare))
    }

    @Test func boardsFollowWebOrderAndDropUnknown() {
        let r = LeaderboardsResult(boards: [StatBoard(key: "unbeaten"), StatBoard(key: "goals_total"),
                                            StatBoard(key: "ppg")])
        #expect(Rankings.boards(r).map(\.key) == ["ppg", "unbeaten"])
        #expect(Rankings.resolveBoard(Rankings.boards(r), wanted: "unbeaten")?.key == "unbeaten")
        #expect(Rankings.resolveBoard(Rankings.boards(r), wanted: "gone")?.key == "ppg")
        #expect(Rankings.resolveBoard([], wanted: nil) == nil)
    }

    @Test func emptyWhenNoBoardRowsAndNoUnranked() {
        #expect(Rankings.isEmpty(LeaderboardsResult(boards: [StatBoard(key: "ppg")])))
        #expect(!Rankings.isEmpty(LeaderboardsResult(boards: [StatBoard(key: "ppg", rows: [row(1)])])))
        #expect(!Rankings.isEmpty(LeaderboardsResult(unranked: [row(nil)])))
    }

    @Test func coverageLinePluralises() {
        let r = LeaderboardsResult(coverage: LeaderboardsCoverage(teams: 84, conferences: 1, minGp: 6))
        #expect(Rankings.coverageLine(r, selectedAge: "U16") == "84 U16 Homegrown teams · 1 conference · min 6 matches")
        #expect(Rankings.coverageLine(LeaderboardsResult(), selectedAge: "U16") == nil)
    }

    @Test func tiedRanksReadT() {
        let rows = [row(1), row(1), row(3), row(nil)]
        #expect((0..<4).map { Rankings.rankLabel(rows, $0) } == ["T1", "T1", "3", "—"])
    }

    @Test func formatsEachBoardsValue() {
        let perGame = StatBoard(key: "ppg", variant: "per_game")
        #expect(Rankings.formatValue(perGame, row(1, value: 2.144)) == "2.14")
        #expect(Rankings.formatValue(perGame, row(1)) == "—")
        #expect(Rankings.formatValue(StatBoard(key: "gd_pg"), row(1, value: 1.2)) == "+1.20")
        #expect(Rankings.formatValue(StatBoard(key: "gd_pg"), row(1, value: -0.5)) == "-0.50")
        #expect(Rankings.formatValue(StatBoard(key: "unbeaten"), row(1, w: 9, d: 3, l: 0)) == "9-3-0")
        #expect(Rankings.formatValue(StatBoard(key: "unbeaten"), row(1, w: 9)) == "9-—-—")
        #expect(Rankings.formatValue(StatBoard(key: "pro_wins"), row(1, value: 2, proGames: 3)) == "2 of 3")
        #expect(Rankings.formatValue(StatBoard(key: "other"), row(1, value: 12)) == "12")
    }

    @Test func sublineParts() {
        #expect(Rankings.clubPrefix(row(1, club: "Blues FC")) == "Blues FC")
        #expect(Rankings.clubPrefix(row(1, club: "Team 1")) == nil)
        #expect(Rankings.conference(row(1, conference: "Northeast")) == "Northeast")
        #expect(Rankings.conference(row(1)) == "—")
        #expect(Rankings.conference(row(1, noConference: true)) == nil)
        #expect(Rankings.matchesPlayed(row(1, gp: 9)) == "9 MP")
        #expect(Rankings.unrankedTitle(minGp: 6, count: 1) == "Too few matches (under 6) — not ranked · 1 team")
        #expect(Rankings.unrankedMore(count: 14, shown: 2) == "+12 more")
        #expect(Rankings.unrankedMore(count: 2, shown: 2) == nil)
    }

    @Test func clientSendsAgeLeagueAndLimit() async throws {
        let recorder = Recorder()
        let client = StubURLProtocol.client(tokens: InMemoryTokenStore(AuthTokens(accessToken: "a", refreshToken: "r"))) {
            recorder.record($0)
            return (200, json(#"{"league": "Homegrown"}"#))
        }
        _ = try await client.leaderboards(ageGroup: "U15")
        let request = try #require(recorder.requests.first)
        #expect(request.url?.path == "/api/leaderboards")
        #expect(request.url?.query == "age_group=U15&league=Homegrown&limit=20")
    }
}

import Foundation
import Testing
@testable import MTKit

private let signedIn = AuthTokens(accessToken: "a", refreshToken: "r")

@Suite struct ConferenceStandingsTests {
    @Test func decodesTableCoverageAndNullPpg() throws {
        let data = json("""
        {"league": "homegrown", "label": "Homegrown",
         "conferences": [{"id": 3, "name": "Northeast", "mp": 3, "w": 2, "d": 1, "l": 0, "gf": 5, "ga": 1,
                          "gd": 4, "pts": 7, "ppg": 2.3333},
                         {"id": 4, "name": "Florida", "mp": 0, "ppg": null}],
         "coverage": {"counted": 3, "total": 9, "same_conference": 2, "other_league": 3, "unplaced": 1,
                      "qualifier": 0, "to_play": 4},
         "team_conference_id": 3}
        """)
        let s = try JSONDecoder.mt.decode(ConferenceStandings.self, from: data)
        #expect(s.conferences.map(\.id) == [3, 4])
        #expect(s.conferences[0].ppgText == "2.33")
        #expect(s.conferences[0].gdText == "+4")
        #expect(s.conferences[1].ppgText == "—")
        #expect(s.conferences[1].gdText == "0")
        #expect(s.coverage.sameConference == 2)
        #expect(s.coverage.toPlay == 4)
        #expect(s.teamConferenceId == 3)
        #expect(ConferenceStandings.rankLabel(s.conferences[0], index: 0) == "1")
        #expect(ConferenceStandings.rankLabel(s.conferences[1], index: 1) == "")
    }

    @Test func decodesEmptyAnswer() throws {
        let s = try JSONDecoder.mt.decode(ConferenceStandings.self, from: json("{}"))
        #expect(s.conferences.isEmpty)
        #expect(s.teamConferenceId == nil)
        #expect(s.coverage == ConferenceCoverage())
    }

    @Test func coverageSentenceStatesTheDenominator() {
        let c = ConferenceCoverage(counted: 3, total: 9, sameConference: 2, otherLeague: 3, unplaced: 1,
                                   qualifier: 0, toPlay: 1)
        #expect(c.sentence(label: "Homegrown") ==
            "From 3 of 9 finished matches involving Homegrown teams. Left out: 3 against another league, "
            + "1 against a team in no conference, 2 within one conference. 1 match still to play.")
        #expect(ConferenceCoverage(counted: 1, total: 1).sentence(label: "Academy")
            == "From 1 of 1 finished match involving Academy teams.")
        #expect(ConferenceCoverage(toPlay: 5).sentence(label: "Academy")
            == "No finished Academy matches between conferences yet. 5 matches still to play.")
    }

    @Test func pppNamesDropTheLeagueTail() {
        #expect(ConferenceStandings.shortName("Northeast (Pro Player Pathway)", league: .ppp) == "Northeast")
        #expect(ConferenceStandings.shortName("Northeast (Pro Player Pathway)", league: .homegrown)
            == "Northeast (Pro Player Pathway)")
        #expect(ConferenceStandings.shortName("(Pro Player Pathway)", league: .ppp) == "(Pro Player Pathway)")
    }

    @Test func initialLeagueFollowsTheListFilter() {
        #expect(ConferenceLeague.initial(listLeague: "Academy") == .academy)
        #expect(ConferenceLeague.initial(listLeague: "Homegrown") == .homegrown)
        #expect(ConferenceLeague.initial(listLeague: nil) == .homegrown)
    }

    @Test func clientSendsLeagueAgeAndTeam() async throws {
        let recorder = Recorder()
        let client = StubURLProtocol.client(tokens: InMemoryTokenStore(signedIn)) { request in
            recorder.record(request)
            return (200, json(#"{"league": "ppp", "label": "Pro Player Pathway", "conferences": []}"#))
        }
        _ = try await client.conferenceStandings(tournamentId: 4, league: .ppp, ageGroupId: 2, teamId: 9)
        _ = try await client.conferenceStandings(tournamentId: 4, league: .academy, ageGroupId: nil, teamId: nil)
        let first = try #require(recorder.requests.first?.url)
        #expect(first.path == "/api/tournaments/4/conference-standings")
        let items = URLComponents(url: first, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(Set(items.map { "\($0.name)=\($0.value ?? "")" }) == ["league=ppp", "age_group_id=2", "team_id=9"])
        #expect(recorder.requests[1].url?.query == "league=academy")
    }
}

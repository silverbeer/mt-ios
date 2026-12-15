import Foundation
import Testing
@testable import MTKit

// SB-1975: the iOS port of the Android FestMotdTest (SB-1950).

private func match(_ id: Int, date: String = "2026-12-03", age: Int? = 5) -> Match {
    Match(id: id, matchDate: date, homeTeamId: 1, awayTeamId: 2, homeTeamName: "H", awayTeamName: "A",
          ageGroupId: age)
}

private func pick(_ id: Int, date: String = "2026-12-03", age: Int? = 5, stage: String? = "ad_cup") -> TournamentMotd {
    TournamentMotd(matchDate: date, ageGroupId: age, stage: stage, match: match(id, date: date, age: age))
}

private func line(_ kind: String, _ pos: Int?, noResults: Bool = false) -> ConferenceLine {
    ConferenceLine(kind: kind, division: DivisionRef(id: 1, name: "Homegrown Northeast"), position: pos,
                   tableSize: 12, wins: 7, draws: 2, losses: 1, ppg: 2.3, noResults: noResults)
}

private func side(_ lines: ConferenceLine..., form: [String] = []) -> MatchupSide {
    MatchupSide(dossier: TeamDossier(conferences: lines,
                                     form: form.enumerated().map { FormEntry(matchId: $0.offset, result: $0.element) }))
}

@Suite struct FestMotdTests {
    // MARK: picksForView

    @Test func onlyTheViewedDaysPicks() {
        let picks = [pick(1, date: "2026-12-02"), pick(2, date: "2026-12-03")]
        #expect(FestMotd.picksForView(picks, day: "2026-12-03").map(\.match.id) == [2])
    }

    @Test func noDayIsNoBanner() {
        #expect(FestMotd.picksForView([pick(1)], day: nil).isEmpty)
        #expect(FestMotd.picksForView([pick(1)], day: " ").isEmpty)
    }

    @Test func ageGroupNarrowsNeverAnotherAgesPick() {
        let picks = [pick(1, age: 5), pick(2, age: 6)]
        #expect(FestMotd.picksForView(picks, day: "2026-12-03", ageGroupId: 6).map(\.match.id) == [2])
        #expect(FestMotd.picksForView(picks, day: "2026-12-03").count == 2)
    }

    @Test func stageNarrowsNilStageIsOneBannerPerStage() {
        let picks = [pick(1, stage: "ad_cup"), pick(2, stage: "showcase")]
        #expect(FestMotd.picksForView(picks, day: "2026-12-03", stage: "showcase").map(\.match.id) == [2])
        #expect(FestMotd.picksForView(picks, day: "2026-12-03", stage: nil).count == 2)
    }

    @Test func prePickWithoutAgeGroupTakesItsMatchs() {
        let p = TournamentMotd(matchDate: "2026-12-03", ageGroupId: nil, stage: "", match: match(1, age: 7))
        #expect(FestMotd.picksForView([p], day: "2026-12-03", ageGroupId: 7).count == 1)
    }

    @Test func pickWithoutMatchDateUsesItsMatchs() {
        let p = TournamentMotd(matchDate: nil, ageGroupId: 5, stage: "", match: match(1, date: "2026-12-03T00:00:00"))
        #expect(FestMotd.picksForView([p], day: "2026-12-03").count == 1)
    }

    @Test func pickWithoutStageIsTheNoRoundSlot() {
        let p = pick(1, stage: nil)
        #expect(FestMotd.pickStage(p) == "")
        #expect(FestMotd.picksForView([p], day: "2026-12-03", stage: "ad_cup").isEmpty)
    }

    // MARK: state / score

    @Test func inProgressIsLiveAndUnplayedHasNoScore() {
        #expect(FestMotd.state("in_progress") == .live)
        #expect(FestMotd.state("forfeit") == .final)
        #expect(FestMotd.state(nil) == .upcoming)
        #expect(!FestMotd.hasScore("scheduled", 0, 0))
        #expect(!FestMotd.hasScore("completed", 1, nil))
        #expect(FestMotd.hasScore("completed", 2, 1))
        #expect(FestMotd.teaser(.final) == "See the result")
    }

    // MARK: copy

    @Test func tidyCopyDropsStagePrefixAndPathwayTails() {
        #expect(FestMotd.tidyCopy("AD Cup MOTD:  IFA (Pro Player Pathway) hosts NEFC", stageLabel: "AD Cup")
                == "IFA hosts NEFC")
        #expect(FestMotd.tidyCopy("MOTD: Big one") == "Big one")
        #expect(FestMotd.tidyCopy(nil) == "")
    }

    @Test func reasonsAcceptObjectsAndStringsDropBlanks() throws {
        let data = json(#"[{"text": "Unbeaten in 9", "kind": "form"}, "Rivals", {"text": "  "}, 7, {"kind": "x"}]"#)
        let reasons = try JSONDecoder.mt.decode([MotdReason].self, from: data)
        #expect(FestMotd.reasonTexts(reasons) == ["Unbeaten in 9", "Rivals"])
        #expect(FestMotd.reasonTexts(nil).isEmpty)
    }

    @Test func bannerReasonsDropSlotOnlyLineAndWithThePanelTableLines() {
        let reasons = ["U17 AD Cup", "IFA: 1st of 12 in Northeast", "NEFC's last 5 results: WWWDW",
                       "Rematch of last year's final"].map(MotdReason.init)
        #expect(FestMotd.bannerReasons(reasons, ageGroup: "U17", stageLabel: "AD Cup", tapeShown: true)
                == ["Rematch of last year's final"])
        #expect(FestMotd.bannerReasons(reasons, ageGroup: "U17", stageLabel: "AD Cup", tapeShown: false).count == 3)
    }

    @Test func shortConferenceStripsLeagueWordAndTail() {
        #expect(FestMotd.shortConference("Homegrown Southeast (Pro Player Pathway)") == "Southeast")
        #expect(FestMotd.shortConference(" ") == nil)
        #expect(FestMotd.shortConference(nil) == nil)
    }

    @Test func ordinals() {
        #expect([1, 2, 3, 4, 11, 12, 13, 21, 22, 111].map(FestMotd.ordinal)
                == ["1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st", "22nd", "111th"])
    }

    // MARK: stats panel

    @Test func tapeSideReadsTheLeagueTableAbsentStaysNil() {
        let s = FestMotd.tapeSide(side(line("league", 2), form: ["W", "X", "L", "D", "W", "W", "L"]), stage: "ad_cup")
        #expect(s.conference == "Northeast")
        #expect(s.position == 2)
        #expect(s.record == "7-2-1")
        #expect(s.ppg == "2.30")
        #expect(s.form.map(\.result) == ["W", "L", "D", "W", "W"])
        #expect(FestMotd.rankLine(s) == "2nd of 12 · Northeast")
        #expect(FestMotd.statsLine(s) == "7-2-1 · 2.30 pts/match")

        let none = FestMotd.tapeSide(nil, stage: nil)
        #expect(none.position == nil)
        #expect(FestMotd.rankLine(none) == nil)
        #expect(FestMotd.statsLine(none) == nil)
    }

    @Test func pathwayPickPrefersPathwayTableEmptyTablesSkipped() {
        let s = FestMotd.tapeSide(side(line("league", 4), line("pathway", 1)), stage: "pro_player_pathway")
        #expect(s.position == 1)
        let t = FestMotd.tapeSide(side(line("league", 4, noResults: true), line("pathway", 3)), stage: "ad_cup")
        #expect(t.position == 3)
        let flexOnly = FestMotd.tapeSide(side(line("flex", 1)), stage: "ad_cup")
        #expect(flexOnly.position == nil)
    }

    @Test func failedDossierDrawsNothing() {
        let failed = MatchupSide(dossier: TeamDossier(error: ToolError(kind: "x")))
        #expect(FestMotd.tape(Matchup(home: failed, away: failed), stage: "ad_cup") == nil)
        #expect(FestMotd.tape(nil, stage: "ad_cup") == nil)
    }

    @Test func headlineOnlyFromKnownTopThreePlaces() {
        func t(_ a: Int?, _ b: Int?) -> FestMotd.Tape {
            FestMotd.Tape(home: .init(conference: "N", position: a, tableSize: 12),
                          away: .init(conference: "S", position: b, tableSize: 12))
        }
        #expect(FestMotd.tapeHeadline(t(1, 1)) == "Both lead their conference")
        #expect(FestMotd.tapeHeadline(t(1, 3)) == "Both top 3 in their conference")
        #expect(FestMotd.tapeHeadline(t(1, 4)) == nil)
        #expect(FestMotd.tapeHeadline(t(1, nil)) == nil)
        #expect(FestMotd.tapeHeadline(nil) == nil)
    }

    // MARK: decode

    @Test func decodesTheEndpointsShapeNullReasonsAndExtraFields() throws {
        let data = json("""
        {"tournament_id": 9, "match_date": "2026-12-03", "motd": null, "picks": [
          {"tournament_id": 9, "match_date": "2026-12-03", "age_group_id": 5, "age_group": "U16", "stage": "ad_cup",
           "stage_label": "AD Cup", "blurb": "Top of the table", "reasons": [{"text": "Unbeaten", "kind": "form"}],
           "selected_by": null, "selected_by_service": "motd-agent",
           "match": {"id": 42, "match_date": "2026-12-03", "home_team_id": 1, "away_team_id": 2,
             "home_team_name": "IFA", "away_team_name": "NEFC", "match_status": "scheduled",
             "tournament_name": "2026 MLS NEXT Fest"}},
          {"match_date": "2026-12-03", "stage": "", "reasons": null,
           "match": {"id": 43, "match_date": "2026-12-03", "home_team_id": 3, "away_team_id": 4,
             "home_team_name": "C", "away_team_name": "D", "match_status": "in_progress"}},
          {"match_date": "2026-12-03", "match": {"id": "not a match"}}]}
        """)
        let r = try JSONDecoder.mt.decode(TournamentMotdResponse.self, from: data)
        #expect(r.picks.map(\.match.id) == [42, 43])
        #expect(r.picks[0].stageLabel == "AD Cup")
        #expect(r.picks[0].match.homeTeamName == "IFA")
        #expect(FestMotd.reasonTexts(r.picks[0].reasons) == ["Unbeaten"])
        #expect(r.picks[1].reasons == nil)
        #expect(FestMotd.state(r.picks[1].match.matchStatus?.rawValue) == .live)
        #expect(try JSONDecoder.mt.decode(TournamentMotdResponse.self,
                                          from: json(#"{"tournament_id": 9, "picks": []}"#)).picks.isEmpty)
        #expect(try JSONDecoder.mt.decode(TournamentMotdResponse.self, from: json("{}")).picks.isEmpty)
    }

    @Test func decodesMatchupFields() throws {
        let data = json("""
        {"match": {"id": 42}, "shares_conference": false,
         "home": {"dossier": {"team": {"id": 1, "name": "IFA"}, "conferences": [
            {"kind": "league", "competition": "League", "division": {"id": 3, "name": "Homegrown Northeast"},
             "position": 1, "table_size": 12, "played": 10, "wins": 8, "draws": 1, "losses": 1, "ppg": 2.5,
             "no_results": false}],
            "form": [{"match_id": 7, "date": "2026-11-20", "opponent": {"id": 2, "name": "X"}, "score": "2-0",
                      "result": "W"}]},
          "badges": []},
         "away": {"dossier": {"error": {"kind": "unavailable", "message": "no"}}}}
        """)
        let m = try JSONDecoder.mt.decode(Matchup.self, from: data)
        let tape = try #require(FestMotd.tape(m, stage: "ad_cup"))
        #expect(FestMotd.rankLine(tape.home) == "1st of 12 · Northeast")
        #expect(FestMotd.statsLine(tape.home) == "8-1-1 · 2.50 pts/match")
        #expect(tape.home.form.map(\.result) == ["W"])
        #expect(tape.away.position == nil)
    }

    // MARK: API

    @Test func motdAsksForTheDay() async throws {
        let recorder = Recorder()
        let client = StubURLProtocol.client(tokens: InMemoryTokenStore(AuthTokens(accessToken: "a", refreshToken: "r"))) {
            recorder.record($0)
            return (200, json(#"{"picks": []}"#))
        }
        _ = try await client.tournamentMotd(tournamentId: 9, date: "2026-12-03")
        _ = try await client.matchup(matchId: 42)
        let requests = recorder.requests
        #expect(requests.first?.url?.path == "/api/tournaments/9/motd")
        #expect(requests.first?.url?.query == "date=2026-12-03")
        #expect(requests.last?.url?.path == "/api/matches/42/matchup")
    }
}

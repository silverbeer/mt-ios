import Foundation
import Testing
@testable import MTKit

/// Expected strings are what the web's `powerRating.js` prints for the same input.
@Suite struct PowerRatingTests {
    private func move(_ fields: String) throws -> PowerRatingTeam.Move {
        try JSONDecoder.mt.decode(PowerRatingTeam.Move.self, from: json(
            #"{"match_id": 1, "opponent": "TSF Academy", \#(fields)}"#))
    }

    private func team(_ fields: String) throws -> PowerRatingTeam {
        try JSONDecoder.mt.decode(PowerRatingTeam.self, from: json("{\(fields)}"))
    }

    @Test func decodesList() throws {
        let r = try JSONDecoder.mt.decode(PowerRatingResult.self, from: json("""
        {"league": "Homegrown", "age_group": "U15", "season": "2026-2027", "listing": "homegrown", "view": "national",
         "conferences": ["Florida", "Northeast"], "run": {"id": 13, "computed_at": "2026-12-20T15:00:00.030237Z"},
         "movement_since": {"run_id": 6, "computed_at": "2026-12-13T10:00:00Z"},
         "publication": {"national": true, "reason": null}, "coverage": {"min_matches": 6, "note": "Note"},
         "tiers": [{"key": "elite", "label": "Elite", "min": 1700}],
         "teams": [{"rank": 1, "team_id": 14, "team": "Cedar Stars", "rating": 1798, "rank_change_7d": 2,
                    "rating_change_7d": -8, "w": 12, "d": 3, "l": 0, "mp": 15, "conference": "Northeast",
                    "conference_rank": 1, "tier": "elite", "badges": ["provisional"], "comparable_nationally": true}],
         "unranked": [{"team_id": 640, "team": "Real Salt Lake", "conference": null,
                       "registered_division": "West", "mp": 4, "needed": 6}]}
        """))
        let row = try #require(r.teams?.first)
        #expect(row.rankChange == 2)
        #expect(row.ratingChange == -8)
        #expect(PowerRating.rowLine(row) == "Northeast · 1st · P 15 · 12-3-0")
        #expect(PowerRating.updated(r.run?.computedAt) == "Dec 20, 2026")
        #expect(r.servedView == .national)
        #expect(r.unrankedRows(in: "Northeast").count == 1)

        let none = try JSONDecoder.mt.decode(PowerRatingResult.self, from: json(
            #"{"view": null, "publication": null, "tiers": [], "teams": [], "unranked": [], "reason": "No run"}"#))
        #expect(none.isEmpty)
        #expect(none.servedView == .conference)
        #expect(none.minMatches == 6)
    }

    @Test func conferenceViewFiltersAndFallsBack() throws {
        let r = try JSONDecoder.mt.decode(PowerRatingResult.self, from: json("""
        {"view": "conference", "conferences": ["Florida", "Northeast"],
         "teams": [{"team_id": 1, "team": "A", "rating": 1500, "w": 1, "d": 0, "l": 0, "mp": 1, "conference": "Florida"},
                   {"team_id": 2, "team": "B", "rating": 1500, "w": 1, "d": 0, "l": 0, "mp": 1, "conference": "Northeast"}],
         "unranked": [{"team_id": 3, "team": "C", "conference": "Florida", "mp": 2}]}
        """))
        #expect(r.conference(wanted: "Northeast") == "Northeast")
        #expect(r.conference(wanted: "Gone") == "Florida")
        #expect(r.rows(in: "Northeast").map(\.id) == [2])
        #expect(r.unrankedRows(in: "Northeast").isEmpty)
        #expect(r.unrankedRows(in: "Florida").map(\.id) == [3])
    }

    @Test func groupsByTierAndKeepsIncomparableApart() {
        let tiers = [PowerRatingResult.Tier(key: "elite", label: "Elite", min: 1700),
                     .init(key: "contender", label: "Contender", min: 1600),
                     .init(key: "above_average", label: "Above average", min: 1500)]
        let groups = PowerRating.groups([
            PowerRatingRow(rank: 1, teamId: 1, tier: "elite"),
            PowerRatingRow(rank: nil, teamId: 2, tier: "elite"),
            PowerRatingRow(rank: 3, teamId: 3),
            PowerRatingRow(rank: 4, teamId: 4, comparableNationally: false),
        ], tiers: tiers)
        #expect(groups.map(\.label) == ["Elite", "Others", "Not yet comparable nationally"])
        #expect(groups.map(\.hint) == ["1,700+", "below 1,500", "shown with their conference"])
        #expect(groups.last?.rows.map(\.id) == [2, 4])
    }

    @Test func movementIsAbsentWithoutAnEarlierRun() {
        func text(_ rank: Int?, _ rating: Int?, _ earlier: Bool = true) -> String? {
            PowerRating.movement(rankChange: rank, ratingChange: rating, hasEarlierRun: earlier)?.text
        }
        #expect(text(nil, nil, false) == nil)
        #expect(text(nil, nil) == "New")
        #expect(text(2, 12) == "▲2 · +12")
        #expect(text(-1, -8) == "▼1 · −8")
        #expect(text(0, 5) == "+5")
        #expect(text(0, 0) == "±0")
        #expect(PowerRating.movement(rankChange: 0, ratingChange: -5, hasEarlierRun: true)?.direction == .down)
        #expect(PowerRating.movement(rankChange: -1, ratingChange: 3, hasEarlierRun: true)?.direction == .down)
        #expect(PowerRating.movement(rankChange: 1, ratingChange: -8, hasEarlierRun: true)?.spoken
                == "up 1 place, rating down 8 this week")
    }

    @Test func numbersMatchTheWeb() {
        #expect([1, 2, 3, 4, 11, 12, 13, 21, 81, 112].map(PowerRating.ordinal)
                == ["1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st", "81st", "112th"])
        #expect([24.4, -57, 0.3, -0.5, 0.5].map(PowerRating.signed) == ["+24", "−57", "±0", "±0", "+1"])
        #expect(PowerRating.number(1642) == "1,642")
        #expect(PowerRating.conferenceLabel(nil, registered: "West") == "West · no League match yet")
        #expect(PowerRating.conferenceLabel(nil, registered: nil) == "No conference")
    }

    @Test func moversAndLedgerReadLikeTheWeb() throws {
        let win = try move(#"""
        "match_date": "2026-10-17", "result": "W", "goals_for": 4, "goals_against": 2, "expected": 0.337,
        "delta": 59.7, "competition": "League", "rating_after": 1491, "opponent_rating": 1498, "doubled": true
        """#)
        #expect(PowerRating.mover(win) == .init(title: "Beat TSF Academy 4–2",
                                               detail: "Oct 17 · expected to take 34% of the points",
                                               delta: "+60", direction: .up))
        #expect(PowerRating.ledgerRow(win) == .init(
            result: "W", title: "4–2 v TSF Academy",
            detail: "Oct 17 · League · ×2 · opponent 1,498 · expected 34%",
            delta: "+60", direction: .up, after: "1,491"))

        let shootout = try move(#"""
        "result": "D", "goals_for": 1, "goals_against": 1, "penalties_for": 4, "penalties_against": 5, "delta": -3
        """#)
        #expect(PowerRating.mover(shootout).detail == "Lost 4–5 on penalties, rated as a draw")
        #expect(PowerRating.ledgerRow(shootout).title == "1–1 v TSF Academy (4–5 pens)")
        // A score the match no longer has is left out, never 0–0.
        #expect(PowerRating.mover(try move(#""result": "L", "delta": -10"#)).title == "Lost to TSF Academy")
    }

    @Test func unratedMatchShowsWhyAndNoChange() throws {
        let m = try JSONDecoder.mt.decode(PowerRatingTeam.Unrated.self, from: json("""
        {"match_id": 1, "match_date": "2026-08-29", "opponent": "Springfield SYC", "result": "L", "goals_for": 0,
         "goals_against": 5, "competition": "Copa Rayados East Coast", "reason_text": "Not a rated tournament"}
        """))
        #expect(PowerRating.unratedRow(m) == .init(result: "L", title: "0–5 v Springfield SYC",
                                                  detail: "Aug 29 · Copa Rayados East Coast · Not a rated tournament"))
    }

    @Test func teamSummaries() throws {
        let t = try team(#"""
        "in_run": true, "rating": 1566, "start_rating": 1500, "rank": 37, "conference": "Northeast",
        "conference_rank": 8, "deltas": [], "listing": "homegrown", "badges": []
        """#)
        #expect(PowerRating.places(t) == "37th nationally · 8th in Northeast")
        #expect(PowerRating.totals(t) == .init(start: "1,500", count: 0, change: "+66", direction: .up, rating: "1,566"))
        let pro = try team(#""in_run": true, "rank": 2, "listing": "pro_academy""#)
        #expect(PowerRating.places(pro) == "2nd of the pro academies")
        #expect(PowerRating.totals(pro) == nil)
        #expect(PowerRating.places(try team(#""in_run": false, "reason": "No rated match""#)) == nil)

        #expect(PowerRating.schedule(.init(rating: 1481, rank: 81, of: 119, scope: "national"), conference: "Northeast")
                == "Average opponent 1,481 — 81st toughest of 119")
        #expect(PowerRating.schedule(.init(rating: 1481, rank: 2, of: 19, scope: "conference"), conference: "Northeast")
                == "Average opponent 1,481 — 2nd toughest of 19 in Northeast")
        #expect(PowerRating.schedule(.init(rating: 1481), conference: nil) == "Average opponent 1,481")
        #expect(PowerRating.schedule(nil, conference: nil) == nil)
    }

    @Test func proListOnlyWhereThereIsOne() {
        #expect(PowerRating.listing(.proAcademy, ageGroup: "U15") == .homegrown)
        #expect(PowerRating.listing(.proAcademy, ageGroup: "U16") == .proAcademy)
    }

    @Test func badgesDropUnknownKeys() {
        #expect(PowerRating.badges(["low_cross_conference", "later"]).map(\.label) == ["Low cross-conf."])
    }

    /// The numbers on the How it works screen, as the web shows them.
    @Test func modelMatchesTheWeb() {
        func change(_ rating: Double, _ opponent: Double, _ home: Double, _ gf: Int, _ ga: Int) -> String {
            PowerRating.signed(PowerRatingModel.change(rating: rating, opponent: opponent, home: home,
                                                       goalsFor: gf, goalsAgainst: ga))
        }
        #expect(change(1600, 1500, 50, 2, 0) == "+13")
        #expect(change(1600, 1500, 50, 0, 1) == "−21")
        #expect(change(1500, 1700, 0, 1, 0) == "+23")
        #expect([0.0, 50, 100, 200, 300].map { PowerRating.percent(PowerRatingModel.expected(1500 + $0, 1500)) }
                == ["50%", "57%", "64%", "76%", "85%"])
        #expect(PowerRatingModel.carriedOver(1800) == 1590)
        #expect(PowerRatingModel.carriedOver(1400) == 1470)
        #expect(PowerRatingModel.marginFactor(-5) == 1.75)
    }
}

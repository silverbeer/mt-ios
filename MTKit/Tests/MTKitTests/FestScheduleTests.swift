import Foundation
import Testing
@testable import MTKit

private let signedIn = AuthTokens(accessToken: "a", refreshToken: "r")
private let phoenix = TimeZone(identifier: "America/Phoenix")!
private let days = [FilterDay(date: "2026-12-10", count: 150), FilterDay(date: "2026-12-11", count: 135),
                    FilterDay(date: "2026-12-12", count: 90)]

private func m(_ id: Int, _ kickoff: String? = nil, date: String? = "2026-12-10") -> TournamentMatch {
    TournamentMatch(id: id, matchDate: date, scheduledKickoff: kickoff)
}

@Suite struct FestScheduleTests {
    @Test func largeMeansOver300() {
        #expect(!TournamentSummary(id: 1, matchCount: 300).isLarge)
        #expect(TournamentSummary(id: 1, matchCount: 301).isLarge)
        #expect(FestSchedule.pageSize == 200)
    }

    @Test func ageGroupOpensOnTheFirstPlayingThatDay() {
        let ages = [FilterAgeGroup(id: 1, name: "U13", matches: 10, matchesOnDate: 0),
                    FilterAgeGroup(id: 2, name: "U14", matches: 10, matchesOnDate: 4)]
        #expect(FestSchedule.pickAgeGroup(ages) == 2)
    }

    @Test func ageGroupFallsBackToFirstWithMatchesAndHonoursWanted() {
        let ages = [FilterAgeGroup(id: 1, name: "U13", matches: 0),
                    FilterAgeGroup(id: 2, name: "U14", matches: 7),
                    FilterAgeGroup(id: 3, name: "U15", matches: 7)]
        #expect(FestSchedule.pickAgeGroup(ages) == 2)
        #expect(FestSchedule.pickAgeGroup(ages, wanted: 3) == 3)
        #expect(FestSchedule.pickAgeGroup(ages, wanted: 99) == 2)
        #expect(FestSchedule.pickAgeGroup([]) == nil)
    }

    @Test func uncountedAgeGroupsCountAsHavingMatches() {
        #expect(FestSchedule.pickAgeGroup([FilterAgeGroup(id: 1, name: "U13"), FilterAgeGroup(id: 2, name: "U14")]) == 1)
    }

    @Test func defaultDayIsWantedThenTodayThenFirst() {
        #expect(FestSchedule.pickDefaultDay(days, today: "2026-12-11", wanted: "2026-12-12") == "2026-12-12")
        #expect(FestSchedule.pickDefaultDay(days, today: "2026-12-11", wanted: "2027-01-01") == "2026-12-11")
        #expect(FestSchedule.pickDefaultDay(days, today: "2026-11-29") == "2026-12-10")
        #expect(FestSchedule.pickDefaultDay(nil, today: "2026-12-10") == nil)
        #expect(FestSchedule.pickDefaultDay([FilterDay(date: "garbage")], today: nil) == nil)
    }

    @Test func dateKeysMustBeRealDays() {
        #expect(FestSchedule.isDateKey("2026-12-10"))
        #expect(!FestSchedule.isDateKey("2026-02-30"))
        #expect(!FestSchedule.isDateKey("2026-12-10T00:00:00"))
        #expect(!FestSchedule.isDateKey(nil))
    }

    @Test func adjacentDayStopsAtTheEnds() {
        #expect(FestSchedule.adjacentDay(days, "2026-12-10", step: -1) == nil)
        #expect(FestSchedule.adjacentDay(days, "2026-12-10", step: 1) == "2026-12-11")
        #expect(FestSchedule.adjacentDay(days, "2026-12-12", step: 1) == nil)
        #expect(FestSchedule.adjacentDay(days, "2030-01-01", step: 1) == nil)
    }

    @Test func dayChipAndLongForm() {
        #expect(FestSchedule.dayChip("2026-12-10") == FestSchedule.DayChip(weekday: "Thu", day: "10", month: "Dec"))
        #expect(FestSchedule.formatDayLong("2026-12-10") == "Thursday, December 10")
        #expect(FestSchedule.formatDayLong("nope") == "")
    }

    @Test func dayKeyIsTheVenueCalendarDay() throws {
        let instant = try #require(MTDate.timestamp("2026-12-11T05:00:00Z"))
        #expect(FestSchedule.dayKey(instant, in: phoenix) == "2026-12-10")
        #expect(FestSchedule.dayKey(instant, in: TimeZone(identifier: "America/New_York")!) == "2026-12-11")
    }

    @Test func venueZoneReadOffTheState() {
        #expect(FestSchedule.venueZone("Mesa, Arizona") == phoenix)
        #expect(FestSchedule.venueZone("Mesa, AZ") == phoenix)
        #expect(FestSchedule.venueZone("Oceanside, CA") == TimeZone(identifier: "America/Los_Angeles"))
        #expect(FestSchedule.venueZone("Florida") == TimeZone(identifier: "America/New_York"))
        #expect(FestSchedule.venueZone("Somewhere") == nil)
        #expect(FestSchedule.venueZone(nil) == nil)
    }

    @Test func kickoffFormatsInVenueTime() {
        #expect(FestSchedule.formatKickoff("2026-12-10T15:00:00+00:00", zone: phoenix) == "8:00 AM")
        #expect(FestSchedule.formatKickoff("2026-12-10T15:00:00Z", zone: phoenix) == "8:00 AM")
        #expect(FestSchedule.formatKickoff("2026-12-10T15:00:00", zone: phoenix) == "8:00 AM")
        #expect(FestSchedule.formatKickoff(nil, zone: phoenix) == nil)
        #expect(FestSchedule.formatKickoff("soon", zone: phoenix) == nil)
        #expect(FestSchedule.zoneAbbreviation(phoenix) == "MST")
    }

    @Test func timeSlotsInKickoffOrderTBDLast() {
        let slots = FestSchedule.timeSlots([
            m(3, nil),
            m(2, "2026-12-10T17:00:00+00:00"),
            m(1, "2026-12-10T15:00:00+00:00"),
            m(4, "2026-12-10T15:00:00+00:00"),
        ], zone: phoenix)
        #expect(slots.map(\.label) == ["8:00 AM", "10:00 AM", nil])
        #expect(slots[0].matches.map(\.id) == [1, 4])
        #expect(slots[2].key == "tbd")
    }

    @Test func byDayUndatedLast() {
        let groups = FestSchedule.byDay([m(1, date: "2026-12-11"), m(2, date: nil), m(3, date: "2026-12-10")])
        #expect(groups.map(\.date) == ["2026-12-10", "2026-12-11", nil])
    }

    @Test func appendPageDropsDuplicateIds() {
        #expect(FestSchedule.appendPage([m(1), m(2)], [m(2), m(3)]).map(\.id) == [1, 2, 3])
    }

    @Test func mixedAgeGroupsOnlyWhenTwoOrMoreAgesAreListed() {
        let u15 = AgeGroup(id: 3, name: "U15")
        let u16 = AgeGroup(id: 4, name: "U16")
        #expect(!FestSchedule.mixesAgeGroups([]))
        #expect(!FestSchedule.mixesAgeGroups([TournamentMatch(id: 1, ageGroup: u15), TournamentMatch(id: 2, ageGroup: u15)]))
        #expect(!FestSchedule.mixesAgeGroups([TournamentMatch(id: 1, ageGroup: u15), TournamentMatch(id: 2)]))
        #expect(FestSchedule.mixesAgeGroups([TournamentMatch(id: 1, ageGroup: u15), TournamentMatch(id: 2, ageGroup: u16)]))
    }

    @Test func showingLabelOnlyWhenMoreRemain() {
        #expect(FestSchedule.showingLabel(loaded: 200, total: 412) == "Showing 200 of 412 matches")
        #expect(FestSchedule.showingLabel(loaded: 412, total: 412) == nil)
    }

    @Test func scoreLineWithPens() {
        #expect(FestSchedule.scoreLine(TournamentMatch(id: 1, homeScore: 1)) == nil)
        #expect(FestSchedule.scoreLine(TournamentMatch(id: 1, homeScore: 2, awayScore: 1)) == "2–1")
        #expect(FestSchedule.scoreLine(TournamentMatch(id: 1, homeScore: 1, awayScore: 1,
                                                       homePenaltyScore: 4, awayPenaltyScore: 3)) == "1–1 (4–3 pens)")
    }

    @Test func stageLinePrefersBackendStageThenFallsBack() {
        #expect(FestSchedule.stageLine(TournamentMatch(id: 1, stageLabel: "Showcase", stageGroup: "Group 17"))
            == "Showcase · Group 17")
        #expect(FestSchedule.stageLine(TournamentMatch(id: 1, tournamentRound: "round_of_16")) == "Round of 16")
        #expect(FestSchedule.stageLine(TournamentMatch(id: 1, tournamentGroup: "HD · A", tournamentRound: "group_stage"))
            == "Group Stage · HD · A")
        #expect(FestSchedule.stageLine(TournamentMatch(id: 1)) == nil)
    }

    @Test func stateFromStatus() {
        #expect(FestSchedule.state(TournamentMatch(id: 1, matchStatus: .live)) == .live)
        #expect(FestSchedule.state(TournamentMatch(id: 1, matchStatus: .unknown("in_progress"))) == .live)
        #expect(FestSchedule.state(TournamentMatch(id: 1, matchStatus: .completed)) == .final)
        #expect(FestSchedule.state(TournamentMatch(id: 1)) == .scheduled)
        #expect(FestSchedule.state(TournamentMatch(id: 1, matchStatus: .postponed)) == .other)
    }

    // MARK: Wire

    @Test func decodesFiltersKeepingNullApartFromEmpty() throws {
        let data = json("""
        {"facets_available": true, "age_groups": [{"id": 3, "name": "U15", "matches": 412, "matches_on_date": null}],
         "groups": [{"key": "HD · A", "division": "HD", "stage": "group_stage", "round": "group_stage", "matches": 6}],
         "days": [{"date": "2026-12-10", "count": 150}], "conferences": [], "unplaced": {"count": 26, "total": 298},
         "leagues": [{"league": "Homegrown", "match_count": 189}], "stages": null, "unstaged_count": 72,
         "today": "2026-12-10"}
        """)
        let f = try JSONDecoder.mt.decode(TournamentFilters.self, from: data)
        #expect(f.ageGroups == [FilterAgeGroup(id: 3, name: "U15", matches: 412)])
        #expect(f.groups?.first?.key == "HD · A")
        #expect(f.conferences == [])
        #expect(f.stages == nil)
        #expect(f.leagues?.first?.matchCount == 189)
        #expect(f.leagues?.first?.teamCount == nil)
        #expect(f.unplaced == FilterUnplaced(count: 26, total: 298))
        #expect(f.unstagedCount == 72)
        #expect(f.today == "2026-12-10")

        let bare = try JSONDecoder.mt.decode(TournamentFilters.self, from: json("{}"))
        #expect(!bare.facetsAvailable)
        #expect(bare.ageGroups.isEmpty)
        #expect(bare.days == nil)
    }

    @Test func clientRequestsACanonicalPageForTheDay() async throws {
        let recorder = Recorder()
        let client = StubURLProtocol.client(tokens: InMemoryTokenStore(signedIn)) { request in
            recorder.record(request)
            return (200, json(#"{"matches": [{"id": 9}], "total": 412, "limit": 200, "offset": 200}"#))
        }
        let key = FestPageKey(ageGroupId: 3, day: "2026-12-10",
                              selection: FestFilters.Selection(league: "Homegrown", group: "HD · A"))
        let page = try await client.festPage(tournamentId: 4, key: key, groups: nil, offset: 200)
        #expect(page.matches.map(\.id) == [9])
        #expect(page.total == 412)
        let request = try #require(recorder.requests.first)
        #expect(request.url?.path == "/api/tournaments/4/matches")
        #expect(request.url?.query?.removingPercentEncoding
            == "age_group_id=3&group=HD · A&league=Homegrown&limit=200&offset=200&on_date=2026-12-10&round=group_stage")
    }

    @Test func teamPageAsksForTheWholeScheduleWithoutDayOrFilters() async throws {
        let recorder = Recorder()
        let client = StubURLProtocol.client(tokens: InMemoryTokenStore(signedIn)) { request in
            recorder.record(request)
            return (200, json(#"{"matches": []}"#))
        }
        let key = FestPageKey(ageGroupId: nil, day: "2026-12-10", selection: FestFilters.Selection(stage: "showcase"),
                              teamId: 12)
        _ = try await client.festPage(tournamentId: 4, key: key, groups: nil, offset: 0)
        #expect(recorder.requests.first?.url?.query == "limit=200&offset=0&team_id=12")
    }

    @Test func clientRequestsFiltersAndTeams() async throws {
        let recorder = Recorder()
        let client = StubURLProtocol.client(tokens: InMemoryTokenStore(signedIn)) { request in
            recorder.record(request)
            if request.url?.path.hasSuffix("/teams") == true {
                return (200, json(#"[{"team_id": 12, "name": "IFA", "logo_url": "x", "age_groups": [{"id": 3, "name": "U15"}]}]"#))
            }
            return (200, json(#"{"age_groups": []}"#))
        }
        _ = try await client.tournamentFilters(id: 4, ageGroupId: 3, onDate: "2026-12-10")
        let teams = try await client.tournamentTeams(id: 4, q: "if", limit: FestTeams.limit)
        #expect(teams.first?.teamId == 12)
        #expect(teams.first?.leagueKnown == true)
        #expect(recorder.paths == ["/api/tournaments/4/filters", "/api/tournaments/4/teams"])
        #expect(recorder.requests[0].url?.query == "age_group_id=3&on_date=2026-12-10")
        #expect(recorder.requests[1].url?.query == "limit=20&q=if")
    }
}

@Suite struct ZoneNoteTests {
    @Test func noteOnlyWhenTheClocksDiffer() {
        let denver = TimeZone(identifier: "America/Denver")!
        let phoenix = TimeZone(identifier: "America/Phoenix")!
        let newYork = TimeZone(identifier: "America/New_York")!
        let winter = ISO8601DateFormatter().date(from: "2026-12-05T12:00:00Z")!
        #expect(FestSchedule.zoneNote(venue: denver, device: newYork, at: winter) == "Times MST (venue)")
        #expect(FestSchedule.zoneNote(venue: denver, device: denver, at: winter) == nil)
        // Phoenix keeps MST all year: in December it reads the same as Denver.
        #expect(FestSchedule.zoneNote(venue: phoenix, device: denver, at: winter) == nil)
    }
}

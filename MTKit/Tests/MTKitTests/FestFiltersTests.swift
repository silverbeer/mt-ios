import Foundation
import Testing
@testable import MTKit

private typealias Selection = FestFilters.Selection

private let hdA = FilterGroup(key: "HD · A", division: "HD", label: "A", stage: "group_stage", round: "group_stage", matches: 6)
private let adA = FilterGroup(key: "AD · A", division: "AD", label: "A", stage: "group_stage", round: "group_stage", matches: 6)
private let show17 = FilterGroup(key: "Showcase · Group 17", division: "Showcase", label: "Group 17", stage: "showcase",
                                 round: "group_stage", matches: 3)
private let gaBracket = FilterGroup(key: "GA Cup Qualifier Bracket A", label: "Bracket A", stage: "ga_cup_qualifier",
                                    round: nil, matches: 4)
private let groups = [hdA, adA, show17, gaBracket]

private let neHg = FilterConference(id: 1, name: "Northeast", league: "Homegrown", teamCount: 17)
private let neAc = FilterConference(id: 420, name: "Northeast", league: "Academy", teamCount: 5)
private let fl = FilterConference(id: 7, name: "Florida", league: "Homegrown", teamCount: 9)
private let confs = [neAc, neHg, fl]

@Suite struct FestFiltersTests {
    @Test func leagueNarrowsGroupsToItsSideAndKeepsSidelessOnes() {
        #expect(FestFilters.groupsForLeague(groups, league: "Homegrown") == [hdA, show17, gaBracket])
        #expect(FestFilters.groupsForLeague(groups, league: "Academy") == [adA, show17, gaBracket])
        #expect(FestFilters.groupsForLeague(groups, league: nil) == groups)
        #expect(FestFilters.groupsForLeague(nil, league: "Academy") == nil)
    }

    @Test func leagueLeavesGroupsAloneWhenNoneCarryThatSide() {
        let unsided = [show17, gaBracket]
        #expect(FestFilters.groupsForLeague(unsided, league: "Homegrown") == unsided)
    }

    @Test func sideReadOffTheKeyWhenDivisionIsMissing() {
        let g = FilterGroup(key: "HD · B")
        #expect(FestFilters.groupsForLeague([g, FilterGroup(key: "AD · B")], league: "Homegrown") == [g])
        #expect(FestFilters.divisionOf("AD · Cup Bracket A") == "AD")
        #expect(FestFilters.divisionOf("Showcase · Group 17") == nil)
    }

    @Test func stageKeepsItsOwnGroups() {
        #expect(FestFilters.groupsForStage(groups, stage: "showcase") == [show17])
        #expect(FestFilters.groupsForStage(groups, stage: "group_stage") == [hdA, adA])
        #expect(FestFilters.groupsForStage(groups, stage: "final") == [])
    }

    @Test func olderAPIUnstagedGroupsExistOnlyUnderGroupStage() {
        let old = [FilterGroup(key: "HD · A"), FilterGroup(key: "AD · A")]
        #expect(FestFilters.groupsForStage(old, stage: "group_stage") == old)
        #expect(FestFilters.groupsForStage(old, stage: "showcase") == [])
    }

    @Test func conferenceBeatsLeagueForTheSide() {
        let offered = FestFilters.offeredGroups(groups, conferences: confs,
                                                selection: Selection(league: "Homegrown", conferenceId: 420,
                                                                     stage: "group_stage"))
        #expect(offered == [adA])
    }

    @Test func groupRoundComesFromItsOption() {
        #expect(FestFilters.groupRound(groups, Selection(group: "HD · A")) == "group_stage")
        #expect(FestFilters.groupRound(groups, Selection(group: "GA Cup Qualifier Bracket A",
                                                         groupStage: "ga_cup_qualifier")) == nil)
        #expect(FestFilters.groupRound(groups, Selection(group: "unknown")) == "group_stage")
        #expect(FestFilters.groupRound(groups, Selection()) == nil)
    }

    @Test func groupLabelIsShortInsideItsOwnStage() {
        #expect(FestFilters.groupLabel(show17, stageKey: "showcase") == "Group 17")
        #expect(FestFilters.groupLabel(show17, stageKey: nil) == "Showcase · Group 17")
        #expect(FestFilters.groupLabel(hdA, stageKey: "group_stage") == "HD · A")
    }

    @Test func conferenceNamesCarryLeagueOnlyWhenShared() {
        #expect(FestFilters.conferenceName(neAc, all: confs) == "Northeast (Academy)")
        #expect(FestFilters.conferenceName(fl, all: confs) == "Florida")
    }

    @Test func conferencesForALeagueHomegrownFirst() {
        #expect(FestFilters.conferencesFor(confs, league: nil) == [neHg, fl, neAc])
        #expect(FestFilters.conferencesFor(confs, league: "Academy") == [neAc])
        #expect(FestFilters.conferencesFor(nil, league: "Academy") == nil)
    }

    @Test func switchingLeagueDropsTheOtherLeaguesConferenceAndAnUnofferedGroup() {
        let s = Selection(conferenceId: 1, group: "HD · A", groupStage: "group_stage")
        #expect(FestFilters.withLeague(s, league: "Academy", groups: groups, conferences: confs)
            == Selection(league: "Academy"))
        let keep = FestFilters.withLeague(Selection(conferenceId: 1), league: "Homegrown", groups: groups,
                                          conferences: confs)
        #expect(keep.conferenceId == 1)
    }

    @Test func changingStageClearsAGroupNotInIt() {
        let s = FestFilters.withGroup(Selection(), group: show17)
        #expect(s.groupStage == "showcase")
        #expect(FestFilters.withStage(s, stage: "group_stage", groups: groups, conferences: confs).group == nil)
        let kept = FestFilters.withStage(s, stage: "showcase", groups: groups, conferences: confs)
        #expect(kept.group == "Showcase · Group 17")
        #expect(kept.groupStage == nil)
    }

    @Test func labelsAndNotes() {
        #expect(FestFilters.leagueLabel(FilterLeague(league: "Homegrown", matchCount: 189, teamCount: 111))
            == "Homegrown (189)")
        #expect(FestFilters.leagueLabel(FilterLeague(league: "Academy")) == "Academy")
        #expect(FestFilters.stageLabel(FilterStage(key: "round_of_16", count: 8)) == "Round of 16 (8)")
        #expect(FestFilters.stageLabel(FilterStage(key: "ga_cup_qualifier", label: "GA Cup Qualifier"))
            == "GA Cup Qualifier")
        #expect(FestFilters.unstagedNote(72) == "72 matches don't have a stage yet")
        #expect(FestFilters.unstagedNote(1) == "1 match doesn't have a stage yet")
        #expect(FestFilters.unstagedNote(0) == nil)
        #expect(FestFilters.unstagedNote(nil) == nil)
    }

    @Test func unplacedNoteOnlyUnderAConferenceOrLeague() {
        let u = FilterUnplaced(count: 26, total: 298)
        #expect(FestFilters.unplacedNote(u, selection: Selection()) == nil)
        #expect(FestFilters.unplacedNote(u, selection: Selection(conferenceId: 1))
            == "26 of 298 teams have no known conference; they appear under All.")
        #expect(FestFilters.unplacedNote(FilterUnplaced(count: 0, total: 298), selection: Selection(league: "Academy")) == nil)
        #expect(FestFilters.unplacedNote(nil, selection: Selection(league: "Academy")) == nil)
    }

    @Test func panelCountCountsGroupStageAndConference() {
        #expect(Selection(league: "Academy").panelCount == 0)
        #expect(Selection(conferenceId: 1, stage: "showcase", group: "x").panelCount == 3)
    }

    @Test func emptyTextNamesTheSelection() {
        #expect(FestFilters.emptyText(ageName: "U15", day: "2026-12-08", selection: Selection(conferenceId: 420),
                                      conferences: confs, stages: nil)
            == "No U15 Northeast (Academy) matches on Tuesday, December 8.")
        #expect(FestFilters.emptyText(ageName: "U15", day: "2026-12-08",
                                      selection: Selection(league: "Academy", stage: "showcase"), conferences: confs,
                                      stages: [FilterStage(key: "showcase", label: "Showcase", count: 3)])
            == "No U15 Academy Showcase matches on Tuesday, December 8.")
        #expect(FestFilters.emptyText(ageName: nil, day: nil, selection: Selection(), conferences: nil, stages: nil)
            == "No matches yet.")
    }
}

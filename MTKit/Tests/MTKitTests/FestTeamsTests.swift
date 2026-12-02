import Foundation
import Testing
@testable import MTKit

private let ifa = TournamentTeam(teamId: 12, name: "IFA", clubName: "Intercontinental Football Academy",
                                 ageGroups: [AgeGroup(id: 3, name: "U15")], league: "Homegrown")

private func with(_ t: TournamentTeam, _ change: (inout TournamentTeam) -> Void) -> TournamentTeam {
    var copy = t
    change(&copy)
    return copy
}

@Suite struct FestTeamsTests {
    @Test func queryNeedsTwoTrimmedCharacters() {
        #expect(FestTeams.query("") == nil)
        #expect(FestTeams.query(" i ") == nil)
        #expect(FestTeams.query(" if ") == "if")
    }

    @Test func subtitleNamesClubAgesAndLeague() {
        #expect(FestTeams.subtitle(ifa) == "Intercontinental Football Academy · U15 · Homegrown")
    }

    @Test func unknownLeagueIsNotClaimedAndSameNameClubIsNotRepeated() {
        let t = with(ifa) { $0.clubName = "IFA"; $0.league = nil; $0.leagueKnown = false }
        #expect(FestTeams.subtitle(t) == "U15")
        #expect(FestTeams.subtitle(with(ifa) { $0.clubName = "IFA"; $0.league = "Academy"; $0.leagueKnown = false })
            == "U15")
    }

    @Test func chipLabelAddsAgesUnlessTheNameHasThem() {
        #expect(FestTeams.chipLabel(ifa) == "IFA U15")
        #expect(FestTeams.chipLabel(with(ifa) { $0.name = "IFA U15" }) == "IFA U15")
        #expect(FestTeams.chipLabel(with(ifa) { $0.ageGroups = [] }) == "IFA")
    }

    @Test func ageOptionsMergeSearchAndMatchAgesYoungestFirst() {
        let club = with(ifa) {
            $0.ageGroups = [AgeGroup(id: 5, name: "U17"), AgeGroup(id: 3, name: "U15"), AgeGroup(id: 7, name: "U19")]
        }
        let match = TournamentMatch(id: 1, ageGroup: AgeGroup(id: 4, name: "U16"))
        #expect(FestTeams.ageOptions(club, matches: [match]).map(\.name) == ["U15", "U16", "U17", "U19"])
        #expect(FestTeams.ageOptions(ifa, matches: [TournamentMatch(id: 1, ageGroup: AgeGroup(id: 3, name: "U15"))])
            .count == 1)
    }
}

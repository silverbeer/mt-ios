import Foundation
import Testing
@testable import MTKit

private let signedIn = AuthTokens(accessToken: "t", refreshToken: "r")

@Suite struct FollowTests {
    @Test func decodesSquadFollowAndScope() throws {
        let data = json("""
        {"follows": [{"team_id": 7, "age_group_id": 3, "age_group": {"id": 3, "name": "U15"}, "team": {"id": 7, "name": "IFA"}},
                     {"team_id": 7, "age_group_id": 4, "team": {"id": 7, "name": "IFA"}},
                     {"team_id": 8, "age_group_id": null, "team": {"id": 8, "name": "Blues"}}]}
        """)
        let follows = try JSONDecoder.mt.decode(FollowsResponse.self, from: data).follows
        #expect(follows.map(\.key) == [FollowKey(teamId: 7, ageGroupId: 3), FollowKey(teamId: 7, ageGroupId: 4),
                                       FollowKey(teamId: 8)])
        #expect(follows.map(\.scopeLabel) == ["U15 only", "One age group", "All age groups"])
        #expect(Set(follows.map(\.id)).count == 3)
    }

    @Test func coversWholeTeamSquadAndUnknownAge() {
        let keys: Set<FollowKey> = [FollowKey(teamId: 7, ageGroupId: 3), FollowKey(teamId: 8)]
        #expect(keys.covers(teamId: 7, ageGroupId: 3))
        #expect(!keys.covers(teamId: 7, ageGroupId: 4))
        #expect(keys.covers(teamId: 7, ageGroupId: nil))
        #expect(keys.covers(teamId: 8, ageGroupId: 5))
        #expect(!keys.covers(teamId: 9, ageGroupId: nil))
    }

    @Test func toggleTargetNarrowsOnlyWithoutWholeTeamFollow() {
        let squad: Set<FollowKey> = [FollowKey(teamId: 7, ageGroupId: 3)]
        #expect(squad.toggleTarget(teamId: 7, ageGroupId: 3) == FollowKey(teamId: 7, ageGroupId: 3))
        #expect(squad.toggleTarget(teamId: 7, ageGroupId: nil) == FollowKey(teamId: 7))
        let whole: Set<FollowKey> = [FollowKey(teamId: 7)]
        #expect(whole.toggleTarget(teamId: 7, ageGroupId: 3) == FollowKey(teamId: 7))
    }

    @Test func removesSquadOrEveryFollowOfTeam() {
        #expect(FollowKey(teamId: 7).removes(FollowKey(teamId: 7, ageGroupId: 3)))
        #expect(FollowKey(teamId: 7, ageGroupId: 3).removes(FollowKey(teamId: 7, ageGroupId: 3)))
        #expect(!FollowKey(teamId: 7, ageGroupId: 3).removes(FollowKey(teamId: 7, ageGroupId: 4)))
        #expect(!FollowKey(teamId: 7, ageGroupId: 3).removes(FollowKey(teamId: 7)))
        #expect(!FollowKey(teamId: 7).removes(FollowKey(teamId: 8)))
    }

    @Test func squadFollowSendsAgeGroupBothWays() async throws {
        let recorder = Recorder()
        let client = StubURLProtocol.client(tokens: InMemoryTokenStore(signedIn)) { request in
            recorder.record(request)
            return request.httpMethod == "DELETE" ? (204, Data()) : (201, json(#"{"team_id": 7, "following": true}"#))
        }
        try await client.follow(teamId: 7, ageGroupId: 3)
        try await client.unfollow(teamId: 7, ageGroupId: 3)
        let body = try JSONSerialization.jsonObject(with: recorder.requests[0].httpBody ?? Data()) as? [String: Int]
        #expect(body == ["team_id": 7, "age_group_id": 3])
        #expect(recorder.requests[1].url?.path == "/api/users/me/team-follows/7")
        #expect(recorder.requests[1].url?.query == "age_group_id=3")
    }

    @Test func matchSquadIsSideAgeElseMatchAge() throws {
        let data = json("""
        {"id": 1, "match_date": "2026-12-05", "home_team_id": 7, "away_team_id": 8,
         "home_team_name": "IFA", "away_team_name": "Blues", "age_group_id": 3, "home_age_group_id": 4}
        """)
        let match = try JSONDecoder.mt.decode(Match.self, from: data)
        #expect(match.squadAgeGroupId(home: true) == 4)
        #expect(match.squadAgeGroupId(home: false) == 3)
    }
}

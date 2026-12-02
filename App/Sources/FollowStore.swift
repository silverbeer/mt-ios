import Foundation
import Observation
import MTKit

/// The signed-in user's followed teams. Follows decide which score updates get pushed.
/// A follow is a whole team or one squad (age group) of it (SB-1645).
@MainActor @Observable
final class FollowStore {
    private(set) var teams: [FollowedTeam] = []
    private(set) var isLoaded = false
    /// Called after a successful follow — the app uses it to ask for notification permission.
    var onFirstFollow: (@MainActor () -> Void)?

    /// Teams with any follow.
    var teamIds: Set<Int> { Set(teams.map(\.teamId)) }
    var keys: Set<FollowKey> { Set(teams.map(\.key)) }

    /// Whether the user hears about the team at `ageGroupId` (nil: at any age group).
    func isFollowing(_ teamId: Int, ageGroupId: Int? = nil) -> Bool {
        keys.covers(teamId: teamId, ageGroupId: ageGroupId)
    }

    func load(using client: APIClient) async throws {
        teams = try await client.follows()
        isLoaded = true
    }

    /// Follow or unfollow `team` at `ageGroupId`. Follow makes a squad follow when the age
    /// group is known; Unfollow removes what `toggleTarget` says covers it.
    func toggle(_ team: TeamRoute, ageGroupId: Int? = nil, using client: APIClient) async throws {
        if isFollowing(team.id, ageGroupId: ageGroupId) {
            try await remove(keys.toggleTarget(teamId: team.id, ageGroupId: ageGroupId), using: client)
        } else {
            let key = FollowKey(teamId: team.id, ageGroupId: ageGroupId)
            teams.insert(FollowedTeam(teamId: team.id, ageGroupId: ageGroupId,
                                      team: .init(id: team.id, name: team.name)), at: 0)
            do {
                try await client.follow(teamId: key.teamId, ageGroupId: key.ageGroupId)
            } catch {
                try? await load(using: client)
                throw error
            }
            onFirstFollow?()
            try? await load(using: client)
        }
    }

    /// Removes exactly this follow (Profile's swipe to unfollow).
    func remove(_ key: FollowKey, using client: APIClient) async throws {
        teams.removeAll { key.removes($0.key) }
        do {
            try await client.unfollow(teamId: key.teamId, ageGroupId: key.ageGroupId)
        } catch {
            try? await load(using: client)
            throw error
        }
    }

    func reset() {
        teams = []
        isLoaded = false
    }
}

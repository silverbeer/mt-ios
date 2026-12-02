import Foundation

// Team follows, notification preferences and APNs device registration
// (backend api/push.py). Follows drive who receives score-update pushes.

public struct FollowedTeam: Codable, Sendable, Equatable, Identifiable, Hashable {
    public struct Team: Codable, Sendable, Equatable, Hashable {
        public struct Named: Codable, Sendable, Equatable, Hashable {
            public var id: Int?
            public var name: String?

            public init(id: Int? = nil, name: String? = nil) {
                self.id = id
                self.name = name
            }
        }
        public var id: Int?
        public var name: String?
        public var club: Named?
        public var division: Named?

        public init(id: Int? = nil, name: String? = nil, club: Named? = nil, division: Named? = nil) {
            self.id = id
            self.name = name
            self.club = club
            self.division = division
        }
    }

    public var teamId: Int
    /// Nil follows every age group of the team; a value follows that squad only (SB-1645).
    public var ageGroupId: Int?
    public var ageGroup: AgeGroup?
    public var createdAt: String?
    public var team: Team?

    public var key: FollowKey { FollowKey(teamId: teamId, ageGroupId: ageGroupId) }
    public var id: FollowKey { key }
    public var name: String { team?.name ?? "Team \(teamId)" }

    /// "U15 only", "One age group" or "All age groups".
    public var scopeLabel: String {
        guard ageGroupId != nil else { return "All age groups" }
        if let name = ageGroup?.name, !name.isEmpty { return "\(name) only" }
        return "One age group"
    }

    /// "Club · Division" — disambiguates teams named after their club.
    public var subtitle: String {
        [team?.club?.name, team?.division?.name].compactMap { $0 }.filter { $0 != name }.joined(separator: " · ")
    }

    public init(teamId: Int, ageGroupId: Int? = nil, ageGroup: AgeGroup? = nil,
                createdAt: String? = nil, team: Team? = nil) {
        self.teamId = teamId
        self.ageGroupId = ageGroupId
        self.ageGroup = ageGroup
        self.createdAt = createdAt
        self.team = team
    }
}

struct FollowsResponse: Decodable, Sendable { var follows: [FollowedTeam] }
struct FollowRequest: Encodable, Sendable {
    var teamId: Int
    var ageGroupId: Int?

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(teamId, forKey: .teamId)
        try c.encodeIfPresent(ageGroupId, forKey: .ageGroupId)
    }

    enum CodingKeys: String, CodingKey { case teamId, ageGroupId }
}

/// One follow: a team, or one squad (age group) of it (SB-1645).
public struct FollowKey: Hashable, Sendable {
    public var teamId: Int
    public var ageGroupId: Int?

    public init(teamId: Int, ageGroupId: Int? = nil) {
        self.teamId = teamId
        self.ageGroupId = ageGroupId
    }

    /// Whether unfollowing this key removes `other`: a whole-team unfollow takes
    /// every follow of the team, a squad unfollow only that squad.
    public func removes(_ other: FollowKey) -> Bool {
        other.teamId == teamId && (ageGroupId == nil || ageGroupId == other.ageGroupId)
    }
}

extension Set where Element == FollowKey {
    /// Whether the user hears about `teamId` at `ageGroupId`. A whole-team follow covers
    /// every age group; with no age group known, any follow of the team counts.
    public func covers(teamId: Int, ageGroupId: Int?) -> Bool {
        contains { $0.teamId == teamId && ($0.ageGroupId == nil || ageGroupId == nil || $0.ageGroupId == ageGroupId) }
    }

    /// What tapping Follow / Following for `teamId` at `ageGroupId` changes. Follow makes a
    /// squad follow when the age group is known. Unfollow removes that squad's follow, but a
    /// whole-team follow (or no age group to narrow by) can only be removed whole.
    public func toggleTarget(teamId: Int, ageGroupId: Int?) -> FollowKey {
        if ageGroupId == nil || contains(FollowKey(teamId: teamId)) { return FollowKey(teamId: teamId) }
        return FollowKey(teamId: teamId, ageGroupId: ageGroupId)
    }
}
struct FollowResponse: Decodable, Sendable { var teamId: Int; var following: Bool }

/// Event types a user can opt in/out of, in display order.
public enum NotificationEvent: String, CaseIterable, Sendable, Identifiable {
    case kickoff, goal, halftime, fulltime
    case yellowCard = "yellow_card"
    case redCard = "red_card"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .kickoff: "Kickoff"
        case .goal: "Goals"
        case .halftime: "Half-time"
        case .fulltime: "Full-time result"
        case .yellowCard: "Yellow cards"
        case .redCard: "Red cards"
        }
    }
}

/// Wire map of event_type → enabled. Keys are passed through untouched (no
/// snake_case conversion) because they are already the backend's event names.
struct PreferencesBody: Codable, Sendable {
    var preferences: [String: Bool]
}

public enum APNsEnvironment: String, Codable, Sendable {
    case sandbox, production
}

struct APNsRegistration: Encodable, Sendable {
    var deviceToken: String
    var environment: APNsEnvironment
    var deviceLabel: String?
    var appVersion: String?
}

public struct APNsDevice: Decodable, Sendable, Equatable {
    public var id: String?
    public var environment: String?
    public var deviceLabel: String?
    public var appVersion: String?
}

public struct TestNotificationResult: Decodable, Sendable, Equatable {
    public var sent: Int
    public var failed: Int
}

extension APIClient {
    public func follows() async throws -> [FollowedTeam] {
        let response: FollowsResponse = try await get("/api/users/me/team-follows")
        return response.follows
    }

    /// Follows the team, or with `ageGroupId` only that squad.
    public func follow(teamId: Int, ageGroupId: Int? = nil) async throws {
        let _: FollowResponse = try await send("POST", "/api/users/me/team-follows",
                                               body: FollowRequest(teamId: teamId, ageGroupId: ageGroupId))
    }

    /// Idempotent. Without `ageGroupId` every follow of the team goes; with it, only that squad's.
    public func unfollow(teamId: Int, ageGroupId: Int? = nil) async throws {
        try await sendIgnoringBody("DELETE", "/api/users/me/team-follows/\(teamId)",
                                   query: ["age_group_id": ageGroupId.map(String.init)])
    }

    public func notificationPreferences() async throws -> [NotificationEvent: Bool] {
        let body: PreferencesBody = try await getRawKeys("/api/users/me/notification-preferences")
        return Self.events(body.preferences)
    }

    @discardableResult
    public func setNotificationPreferences(_ preferences: [NotificationEvent: Bool]) async throws
        -> [NotificationEvent: Bool] {
        let wire = PreferencesBody(preferences: Dictionary(uniqueKeysWithValues: preferences.map { ($0.rawValue, $1) }))
        let body: PreferencesBody = try await sendRawKeys("PUT", "/api/users/me/notification-preferences", body: wire)
        return Self.events(body.preferences)
    }

    @discardableResult
    public func registerDevice(token: Data, environment: APNsEnvironment, label: String?,
                               appVersion: String?) async throws -> APNsDevice {
        try await send("POST", "/api/users/me/apns-devices", body: APNsRegistration(
            deviceToken: Self.hex(token), environment: environment, deviceLabel: label, appVersion: appVersion))
    }

    public func sendTestNotification() async throws -> TestNotificationResult {
        try await send("POST", "/api/users/me/notifications/test", body: [String: String]())
    }

    static func hex(_ token: Data) -> String { token.map { String(format: "%02x", $0) }.joined() }

    private static func events(_ wire: [String: Bool]) -> [NotificationEvent: Bool] {
        Dictionary(uniqueKeysWithValues: wire.compactMap { key, value in
            NotificationEvent(rawValue: key).map { ($0, value) }
        })
    }
}

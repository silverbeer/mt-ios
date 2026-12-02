import Foundation

/// League / conference / stage / group narrowing for a large tournament, ported
/// from the Android client's FestFilters (SB-1885), itself a port of the web's
/// `utils/tournamentDays.js`, so a Group option means the same list on all three.
///
/// Tri-state facets are kept: a nil list is "not known" (hide the control, claim
/// nothing), an empty one is "counted, none".
public enum FestFilters {
    public static let homegrown = "Homegrown"
    public static let academy = "Academy"

    /// The stage key of group-stage pools that name no competition.
    public static let groupStageKey = "group_stage"

    /// The `round=` of a selected group whose option is not known (older API).
    public static let groupFilterRound = "group_stage"

    private static let leagueGroupDivision = [homegrown: "HD", academy: "AD"]
    private static let sides = Set(leagueGroupDivision.values)

    /// Everything picked on top of age group + day.
    public struct Selection: Sendable, Hashable {
        public var league: String?
        public var conferenceId: Int?
        public var stage: String?
        /// A stored `tournament_group` key, as `group=` takes it.
        public var group: String?
        /// The stage of the picked Group option: one key can be an option of two stages.
        public var groupStage: String?

        public init(league: String? = nil, conferenceId: Int? = nil, stage: String? = nil,
                    group: String? = nil, groupStage: String? = nil) {
            self.league = league
            self.conferenceId = conferenceId
            self.stage = stage
            self.group = group
            self.groupStage = groupStage
        }

        public var isEmpty: Bool { league == nil && conferenceId == nil && stage == nil && group == nil }

        /// How many of the panel's choices (group, stage, conference) are set.
        public var panelCount: Int { [group != nil, stage != nil, conferenceId != nil].filter { $0 }.count }
    }

    /// The HD / AD division of a stored group ("HD · A" → HD), when it names one.
    public static func divisionOf(_ key: String?) -> String? {
        guard let key, let range = key.range(of: " · ") else { return nil }
        let head = key[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
        return sides.contains(head) ? head : nil
    }

    private static func side(_ group: FilterGroup) -> String? {
        if let division = group.division, sides.contains(division) { return division }
        return divisionOf(group.key)
    }

    /// Groups worth offering under a league: its side's (HD / AD) when the groups say
    /// which side they are; groups of no side (a competition's, played by both
    /// leagues) are always kept. Otherwise all of them: a guess that hid the viewer's
    /// group would be worse than a long list.
    public static func groupsForLeague(_ groups: [FilterGroup]?, league: String?) -> [FilterGroup]? {
        guard let groups else { return nil }
        guard let league, let side = leagueGroupDivision[league] else { return groups }
        guard groups.contains(where: { Self.side($0) == side }) else { return groups }
        return groups.filter { Self.side($0) == nil || Self.side($0) == side }
    }

    /// Groups under a stage: those that say they are in it.
    public static func groupsForStage(_ groups: [FilterGroup]?, stage: String?) -> [FilterGroup]? {
        guard let groups, let stage else { return groups }
        if groups.contains(where: { $0.stage != nil }) { return groups.filter { $0.stage == stage } }
        // An older API: un-staged groups are group-stage pools only.
        return stage == groupStageKey ? groups : []
    }

    /// The Group control's options for the whole selection: side first, then stage.
    public static func offeredGroups(_ groups: [FilterGroup]?, conferences: [FilterConference]?,
                                     selection: Selection) -> [FilterGroup]? {
        let conference = conferences?.first { $0.id == selection.conferenceId }
        let league = conference?.league ?? selection.league
        return groupsForStage(groupsForLeague(groups, league: league), stage: selection.stage)
    }

    /// The option a selected group is: the one of its stage, else the first with that key.
    public static func findGroup(_ groups: [FilterGroup]?, key: String?, stage: String?) -> FilterGroup? {
        guard let key else { return nil }
        let options = (groups ?? []).filter { $0.key == key }
        return options.first { $0.stage == stage } ?? options.first
    }

    /// The `round=` a selected group is sent with. The API keeps group and round
    /// independent, so a group is sent with the round its option counted; nil when
    /// its matches span several rounds.
    public static func groupRound(_ groups: [FilterGroup]?, _ selection: Selection) -> String? {
        guard let key = selection.group else { return nil }
        guard let option = findGroup(groups, key: key, stage: selection.groupStage ?? selection.stage) else {
            return groupFilterRound
        }
        return option.round
    }

    /// Inside its own (non group-stage) stage a group is its short label ("Showcase ·
    /// Group 17" is "Group 17"); otherwise the stored key keeps "HD · A" and "AD · A" apart.
    public static func groupLabel(_ group: FilterGroup, stageKey: String?) -> String {
        if let stageKey, group.stage == stageKey, stageKey != groupStageKey, let label = group.label.nonBlank {
            return label
        }
        return group.key
    }

    /// Conferences of the league, Homegrown first (the server's order otherwise).
    public static func conferencesFor(_ conferences: [FilterConference]?, league: String?) -> [FilterConference]? {
        guard let conferences else { return nil }
        let list = league == nil ? conferences : conferences.filter { $0.league == league }
        func rank(_ c: FilterConference) -> Int { c.league == homegrown ? 0 : c.league == academy ? 1 : 2 }
        // Stable: enumerated offsets keep the server's order within a rank.
        return list.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element)
    }

    /// "Northeast (Academy)" when another conference shares the name.
    public static func conferenceName(_ c: FilterConference, all: [FilterConference]?) -> String {
        let shared = (all ?? []).contains { $0.id != c.id && $0.name == c.name }
        if shared, let league = c.league { return "\(c.name) (\(league))" }
        return c.name
    }

    /// "Homegrown (189)"; no number when it is not counted.
    public static func leagueLabel(_ l: FilterLeague) -> String {
        l.matchCount.map { "\(l.league) (\($0))" } ?? l.league
    }

    public static func stageLabel(_ s: FilterStage) -> String {
        let name = s.label.nonBlank ?? FestSchedule.humanize(s.key)
        return s.count.map { "\(name) (\($0))" } ?? name
    }

    /// "N matches don't have a stage yet", or nil when 0 / unknown.
    public static func unstagedNote(_ count: Int?) -> String? {
        guard let count, count > 0 else { return nil }
        return count == 1 ? "1 match doesn't have a stage yet" : "\(count) matches don't have a stage yet"
    }

    /// The unplaced-teams note under a chosen conference or league; nil when none are
    /// unplaced, or it is not known.
    public static func unplacedNote(_ unplaced: FilterUnplaced?, selection: Selection) -> String? {
        guard selection.conferenceId != nil || selection.league != nil else { return nil }
        guard let count = unplaced?.count, let total = unplaced?.total, count > 0 else { return nil }
        let noun = count == 1 ? "team has" : "teams have"
        return "\(count) of \(total) \(noun) no known conference; they appear under All."
    }

    /// Picking a league: a conference of the other league is dropped, and a group the
    /// narrowed Group control no longer offers.
    public static func withLeague(_ selection: Selection, league: String?, groups: [FilterGroup]?,
                                  conferences: [FilterConference]?) -> Selection {
        let conf = conferences?.first { $0.id == selection.conferenceId }
        let keepConf = league == nil || conf == nil || conf?.league == league
        var next = selection
        next.league = league
        if !keepConf { next.conferenceId = nil }
        return dropUnofferedGroup(next, groups: groups, conferences: conferences)
    }

    /// Picking a conference narrows Group to its side.
    public static func withConference(_ selection: Selection, conferenceId: Int?, groups: [FilterGroup]?,
                                      conferences: [FilterConference]?) -> Selection {
        var next = selection
        next.conferenceId = conferenceId
        return dropUnofferedGroup(next, groups: groups, conferences: conferences)
    }

    /// Changing stage clears the picked option's stage, and a group not in it.
    public static func withStage(_ selection: Selection, stage: String?, groups: [FilterGroup]?,
                                 conferences: [FilterConference]?) -> Selection {
        var next = selection
        next.stage = stage
        next.groupStage = nil
        return dropUnofferedGroup(next, groups: groups, conferences: conferences)
    }

    public static func withGroup(_ selection: Selection, group: FilterGroup?) -> Selection {
        var next = selection
        next.group = group?.key
        next.groupStage = group?.stage
        return next
    }

    private static func dropUnofferedGroup(_ selection: Selection, groups: [FilterGroup]?,
                                           conferences: [FilterConference]?) -> Selection {
        guard let key = selection.group,
              let offered = offeredGroups(groups, conferences: conferences, selection: selection),
              !offered.contains(where: { $0.key == key }) else { return selection }
        var next = selection
        next.group = nil
        next.groupStage = nil
        return next
    }

    /// The empty-day sentence: "No U15 Northeast (Academy) matches on Tuesday, December 8."
    public static func emptyText(ageName: String?, day: String?, selection: Selection,
                                 conferences: [FilterConference]?, stages: [FilterStage]?) -> String {
        let conf = conferences?.first { $0.id == selection.conferenceId }
        let stage = selection.stage.map { key in stages?.first { $0.key == key }?.label ?? FestSchedule.humanize(key) }
        let what = [ageName, conf.map { conferenceName($0, all: conferences) } ?? selection.league,
                    selection.group, stage]
            .compactMap { $0 }
            .joined(separator: " ")
        let long = FestSchedule.formatDayLong(day)
        let who = what.isEmpty ? "" : "\(what) "
        return long.isEmpty ? "No \(who)matches yet." : "No \(who)matches on \(long)."
    }
}

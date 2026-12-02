import SwiftUI
import MTKit

/// League chips always show; Group, Stage and Conference fold behind a Filters
/// button, with the active choices as clearable chips (Android FestFilterBar,
/// SB-1885). Each control shows only when the server offers its facet.
struct FestFilterBar: View {
    let filters: TournamentFilters
    @Binding var selection: FestFilters.Selection
    @Binding var open: Bool
    /// The age's matches on the day, for "All"; nil renders no number.
    let allCount: Int?

    private var groups: [FilterGroup]? { filters.groups }
    private var conferences: [FilterConference]? { filters.conferences }
    private var offeredGroups: [FilterGroup]? {
        FestFilters.offeredGroups(groups, conferences: conferences, selection: selection)
    }
    private var leagueConfs: [FilterConference]? { FestFilters.conferencesFor(conferences, league: selection.league) }
    private var stages: [FilterStage] { filters.stages ?? [] }

    private var hasPanel: Bool {
        !(offeredGroups ?? []).isEmpty || !stages.isEmpty || !(leagueConfs ?? []).isEmpty
            || selection.panelCount > 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ChipRow {
                leagueChips
                if hasPanel { filtersButton }
            }
            if open {
                panel
            } else {
                ActiveFilterChips(filters: filters, selection: $selection)
            }
        }
    }

    // An empty `leagues` means nobody here is placed in a conference: no toggle.
    @ViewBuilder private var leagueChips: some View {
        if let leagues = filters.leagues, !leagues.isEmpty {
            Chip(title: allCount.map { "All (\($0))" } ?? "All", selected: selection.league == nil) {
                selection = FestFilters.withLeague(selection, league: nil, groups: groups, conferences: conferences)
            }
            ForEach(leagues, id: \.league) { league in
                Chip(title: FestFilters.leagueLabel(league), selected: selection.league == league.league) {
                    selection = FestFilters.withLeague(selection, league: league.league, groups: groups,
                                                       conferences: conferences)
                }
            }
        }
    }

    private var filtersButton: some View {
        let active = selection.panelCount
        return Button(active > 0 ? "Filters (\(active))" : "Filters",
                      systemImage: open ? "chevron.up" : "line.3.horizontal.decrease") {
            withAnimation { open.toggle() }
        }
        .font(.subheadline)
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let offered = offeredGroups, !offered.isEmpty {
                GroupMenu(groups: offered, selection: $selection).padding(.horizontal)
            }
            if !stages.isEmpty { stageChips }
            if let note = FestFilters.unstagedNote(filters.unstagedCount) { Note(text: note) }
            if let shown = leagueConfs, !shown.isEmpty {
                ConferenceMenu(shown: shown, all: conferences, selectedId: selection.conferenceId) { id in
                    selection = FestFilters.withConference(selection, conferenceId: id, groups: groups,
                                                           conferences: conferences)
                }
                .padding(.horizontal)
                Note(text: "Search matches for teams in your conference.")
            }
            if let note = FestFilters.unplacedNote(filters.unplaced, selection: selection) { Note(text: note) }
        }
    }

    private var stageChips: some View {
        ChipRow {
            Chip(title: "All stages", selected: selection.stage == nil) {
                selection = FestFilters.withStage(selection, stage: nil, groups: groups, conferences: conferences)
            }
            ForEach(stages, id: \.key) { stage in
                Chip(title: FestFilters.stageLabel(stage), selected: selection.stage == stage.key) {
                    selection = FestFilters.withStage(selection, stage: stage.key, groups: groups,
                                                      conferences: conferences)
                }
            }
        }
    }
}

/// The panel's choices while it is closed; tapping one clears it.
private struct ActiveFilterChips: View {
    let filters: TournamentFilters
    @Binding var selection: FestFilters.Selection

    private struct Active: Identifiable {
        let id: String
        let label: String
        let clear: () -> Void
    }

    private var active: [Active] {
        var chips: [Active] = []
        if let id = selection.conferenceId {
            let label = filters.conferences?.first { $0.id == id }
                .map { FestFilters.conferenceName($0, all: filters.conferences) } ?? "Conference"
            chips.append(Active(id: "conference", label: label) { selection.conferenceId = nil })
        }
        if let key = selection.stage {
            let label = filters.stages?.first { $0.key == key }?.label ?? FestSchedule.humanize(key)
            chips.append(Active(id: "stage", label: label) {
                selection = FestFilters.withStage(selection, stage: nil, groups: filters.groups,
                                                  conferences: filters.conferences)
            })
        }
        if let key = selection.group {
            chips.append(Active(id: "group", label: key) { selection = FestFilters.withGroup(selection, group: nil) })
        }
        return chips
    }

    var body: some View {
        let chips = active
        if !chips.isEmpty {
            ChipRow {
                ForEach(chips) { chip in
                    Button(action: chip.clear) {
                        HStack(spacing: 4) {
                            Text(chip.label).lineLimit(1)
                            Image(systemName: "xmark").font(.caption2.bold())
                        }
                    }
                    .font(.subheadline)
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .accessibilityLabel("Clear \(chip.label)")
                }
            }
        }
    }
}

private struct GroupMenu: View {
    let groups: [FilterGroup]
    @Binding var selection: FestFilters.Selection

    var body: some View {
        let selected = FestFilters.findGroup(groups, key: selection.group, stage: selection.groupStage ?? selection.stage)
        Menu {
            Button("All groups") { selection = FestFilters.withGroup(selection, group: nil) }
            ForEach(groups, id: \.self) { group in
                Button(label(group)) { selection = FestFilters.withGroup(selection, group: group) }
            }
        } label: {
            MenuLabel(text: selected.map { FestFilters.groupLabel($0, stageKey: selection.stage) } ?? "All groups")
        }
        .buttonStyle(.bordered)
        .accessibilityLabel("Group")
    }

    private func label(_ group: FilterGroup) -> String {
        let name = FestFilters.groupLabel(group, stageKey: selection.stage)
        return group.matches.map { "\(name) (\($0))" } ?? name
    }
}

private struct ConferenceMenu: View {
    let shown: [FilterConference]
    let all: [FilterConference]?
    let selectedId: Int?
    let onSelect: (Int?) -> Void

    /// Consecutive conferences of one league, in `shown`'s order (Homegrown first).
    private var sections: [(league: String, conferences: [FilterConference])] {
        var out: [(league: String, conferences: [FilterConference])] = []
        for conference in shown {
            let league = conference.league ?? "Other"
            if out.last?.league == league {
                out[out.count - 1].conferences.append(conference)
            } else {
                out.append((league, [conference]))
            }
        }
        return out
    }

    var body: some View {
        let selected = all?.first { $0.id == selectedId }
        Menu {
            Button("All conferences") { onSelect(nil) }
            ForEach(sections, id: \.league) { section in
                Section(section.league) {
                    ForEach(section.conferences) { conference in
                        Button(conference.teamCount.map { "\(conference.name) (\($0))" } ?? conference.name) {
                            onSelect(conference.id)
                        }
                    }
                }
            }
        } label: {
            MenuLabel(text: selected.map { FestFilters.conferenceName($0, all: all) } ?? "All conferences")
        }
        .buttonStyle(.bordered)
        .accessibilityLabel("Conference")
    }
}

private struct MenuLabel: View {
    let text: String

    var body: some View {
        HStack(spacing: 4) {
            Text(text).lineLimit(1)
            Image(systemName: "chevron.down").font(.caption)
        }
    }
}

private struct Note: View {
    let text: String

    var body: some View {
        Text(text).font(.caption).foregroundStyle(.secondary).padding(.horizontal)
    }
}

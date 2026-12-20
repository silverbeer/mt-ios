import SwiftUI
import MTKit

/// A large tournament: MLS NEXT Fest, ~2,400 matches (Android FestView, SB-1884).
///
/// Never calls the unpaged detail endpoint (it is capped at 1,000 rows). One age
/// group and one day at a time, 200 rows a page, under kickoff time-slot headers in
/// venue time. All state lives here, on the view that stays on the stack, so Back
/// from a pushed match lands on the same day, filters and loaded pages.
struct FestView: View {
    let tournament: TournamentSummary
    @Environment(AppModel.self) private var app

    @State private var started = false
    @State private var ageGroupId: Int?
    @State private var day: String?
    /// The venue's date, from the server once it answers.
    @State private var today: String?
    @State private var ageGroups: [FilterAgeGroup] = []

    // The filters belong to one age group; `filtersAge` says which, and that the
    // answer (or its failure) is in. Matches wait for it so an age change never
    // fetches the old age's day.
    @State private var filters: TournamentFilters?
    @State private var filtersAge: Int?
    @State private var filtersLoaded: FiltersKey?

    @State private var selection = FestFilters.Selection()
    @State private var filtersOpen = false

    // Team mode: one team's whole schedule, every day, no filters.
    @State private var team: TournamentTeam?
    @State private var teamAge: Int?
    @State private var teamAges: [AgeGroup] = []
    @State private var searching = false
    /// Conference vs conference instead of the match list (SB-1974).
    @State private var showConferences = false

    @State private var matches: [TournamentMatch] = []
    @State private var total = 0
    @State private var nextOffset = 0
    @State private var loadedKey: FestPageKey?
    @State private var loading = false
    @State private var loadingMore = false
    @State private var error: String?

    // Match of the Day picks (SB-1975): decoration on the list, so a failure is
    // no banner, never an error.
    @State private var motdPicks: [TournamentMotd] = []
    @State private var motdLoaded: MotdKey?

    private var zone: TimeZone { FestSchedule.venueZone(tournament.location) ?? .current }

    private struct FiltersKey: Hashable {
        var age: Int
        var onDate: String?
    }

    private var filtersKey: FiltersKey? {
        ageGroupId.map { FiltersKey(age: $0, onDate: day ?? today) }
    }

    private var pageKey: FestPageKey? {
        if let team { return FestPageKey(ageGroupId: teamAge, day: nil, teamId: team.teamId) }
        guard let age = ageGroupId, filtersAge == age else { return nil }
        return FestPageKey(ageGroupId: age, day: day, selection: selection)
    }

    private struct MotdKey: Hashable {
        var tournament: Int
        /// Nil asks for every pick in the tournament: team mode has no day chip.
        var day: String?
    }

    /// With a day open only that day's picks are asked for. Day mode waits for the
    /// filters, which settle the day.
    private var motdKey: MotdKey? {
        if team != nil { return MotdKey(tournament: tournament.id, day: nil) }
        guard let age = ageGroupId, filtersAge == age else { return nil }
        return MotdKey(tournament: tournament.id, day: day)
    }

    /// The picks for the viewed day (the open chip, else the venue's today), age
    /// group and stage. Never another day's, age's or stage's.
    private var viewedMotds: [TournamentMotd] {
        let viewedDay = team != nil ? nil : day
        return FestMotd.picksForView(motdPicks, day: viewedDay ?? today ?? FestSchedule.dayKey(Date(), in: zone),
                                     ageGroupId: team != nil ? teamAge : ageGroupId,
                                     stage: team != nil ? nil : selection.stage)
    }

    private var ageName: String? {
        ageGroups.first { $0.id == ageGroupId }?.name ?? tournament.ageGroups.first { $0.id == ageGroupId }?.name
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if showConferences && team == nil {
                ConferenceStandingsView(tournamentId: tournament.id,
                                        ageGroups: ageGroups.isEmpty ? fallbackAgeGroups : ageGroups,
                                        initialAgeGroupId: ageGroupId, initialLeague: selection.league)
            } else {
                content.frame(maxHeight: .infinity)
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Find a club or team", systemImage: "magnifyingglass") { searching.toggle() }
            }
        }
        .navigationDestination(for: ClubDayRoute.self) { ClubDayView(route: $0) }
        .task { await start() }
        .task(id: filtersKey) { await loadFilters(force: false) }
        .task(id: pageKey) { await loadFirstPage(force: false) }
        .task(id: motdKey) { await loadMotd(force: false) }
        .onChange(of: matches) { _, loaded in
            guard let team else { return }
            let merged = FestTeams.ageOptions(TournamentTeam(teamId: team.teamId, ageGroups: teamAges), matches: loaded)
            if merged != teamAges { teamAges = merged }
        }
    }

    // MARK: Header (stays put while the list scrolls)

    @ViewBuilder private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            if searching {
                FestTeamSearch(tournamentId: tournament.id, onPick: pick, onClose: { searching = false })
            }
            if let team {
                teamHeader(team)
            } else {
                dayHeader
            }
        }
        .padding(.vertical, 8)
    }

    private func teamHeader(_ team: TournamentTeam) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button { self.team = nil } label: {
                    HStack(spacing: 6) {
                        ClubBadge(name: team.name, size: 18)
                        Text(FestTeams.chipLabel(team)).lineLimit(1)
                        Image(systemName: "xmark").font(.caption2.bold())
                    }
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .accessibilityLabel("\(FestTeams.chipLabel(team)). Back to the day view")
                Spacer()
                timesLabel
            }
            .padding(.horizontal)
            if teamAges.count > 1 {
                ChipRow {
                    Chip(title: "All ages", selected: teamAge == nil) { teamAge = nil }
                    ForEach(teamAges) { age in
                        Chip(title: age.name, selected: teamAge == age.id) { teamAge = age.id }
                    }
                }
            }
            ClubDayLink(tournament: tournament, team: team,
                        day: day ?? today ?? FestSchedule.dayKey(Date(), in: zone))
                .padding(.horizontal)
        }
    }

    @ViewBuilder private var dayHeader: some View {
        Picker("View", selection: $showConferences) {
            Text("Fixtures").tag(false)
            Text("Conferences").tag(true)
        }
        .pickerStyle(.segmented)
        .padding(.horizontal)
        if !showConferences { dayControls }
    }

    @ViewBuilder private var dayControls: some View {
        HStack {
            AgeGroupMenu(ageGroups: ageGroups.isEmpty ? fallbackAgeGroups : ageGroups, selectedId: ageGroupId,
                         onSelect: selectAge)
            Spacer()
            timesLabel
        }
        .padding(.horizontal)
        if let days = filters?.days, !days.isEmpty {
            DayStrip(days: days, selected: day, today: today) { day = $0 }
        }
        if let filters {
            FestFilterBar(filters: filters, selection: $selection, open: $filtersOpen,
                          allCount: ageGroups.first { $0.id == ageGroupId }?.matchesOnDate)
        }
    }

    private var timesLabel: some View {
        HStack(spacing: 6) {
            if loading && !matches.isEmpty { ProgressView().controlSize(.mini) }
            Text("Times \(FestSchedule.zoneAbbreviation(zone))").font(.caption).foregroundStyle(.secondary)
        }
    }

    private var fallbackAgeGroups: [FilterAgeGroup] {
        tournament.ageGroups.map { FilterAgeGroup(id: $0.id, name: $0.name) }
    }

    // MARK: Content

    @ViewBuilder private var content: some View {
        if let error {
            ContentUnavailableView {
                Label("Couldn't load", systemImage: "exclamationmark.triangle")
            } description: {
                Text(error)
            } actions: {
                Button("Try Again") { Task { await refresh() } }
            }
        } else if waiting {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if matches.isEmpty, let team {
            ContentUnavailableView("No Matches", systemImage: "sportscourt", description: Text(teamEmptyText(team)))
        } else if matches.isEmpty {
            emptyDay
        } else {
            FestMatchList(matches: matches, byDay: team != nil || (filters?.days ?? []).isEmpty, zone: zone,
                          showing: FestSchedule.showingLabel(loaded: matches.count, total: total),
                          loadingMore: loadingMore, loadMore: loadMore,
                          motds: viewedMotds, motdIds: Set(motdPicks.map(\.match.id)),
                          motdShowAge: (team != nil ? teamAge : ageGroupId) == nil)
                .refreshable { await refresh() }
        }
    }

    private var emptyDay: some View {
        ContentUnavailableView {
            Label("No Matches", systemImage: "sportscourt")
        } description: {
            Text(FestFilters.emptyText(ageName: ageName, day: day, selection: selection,
                                       conferences: filters?.conferences, stages: filters?.stages))
        } actions: {
            if !selection.isEmpty {
                Button("Clear Filters") { selection = FestFilters.Selection() }
            }
        }
    }

    /// A new age group's rows are not the old one's: spin, don't show stale.
    private var waiting: Bool {
        if team == nil && (ageGroupId == nil || filtersAge != ageGroupId) { return true }
        return matches.isEmpty && (loading || loadedKey != pageKey)
    }

    private func teamEmptyText(_ team: TournamentTeam) -> String {
        let age = teamAges.first { $0.id == teamAge }.map { "\($0.name) " } ?? ""
        return "No \(age)matches for \(team.name) yet."
    }

    // MARK: Actions

    private func selectAge(_ id: Int) {
        guard id != ageGroupId else { return }
        // A group belongs to its age group; league / conference / stage carry over.
        selection.group = nil
        selection.groupStage = nil
        ageGroupId = id
    }

    private func pick(_ picked: TournamentTeam) {
        // A new team starts on All ages.
        teamAge = nil
        teamAges = FestTeams.ageOptions(picked)
        team = picked
        searching = false
        showConferences = false
    }

    // MARK: Loading

    /// Which age group to open on. Sent with the venue's calendar day as best we
    /// know it; the server's `today` is not known until it answers.
    private func start() async {
        guard !started else { return }
        let deviceToday = FestSchedule.dayKey(Date(), in: zone)
        do {
            let f = try await app.client.tournamentFilters(id: tournament.id, onDate: deviceToday)
            today = f.today ?? deviceToday
            ageGroups = f.ageGroups
            if ageGroupId == nil {
                ageGroupId = FestSchedule.pickAgeGroup(f.ageGroups) ?? tournament.ageGroups.first?.id
            }
        } catch {
            if Task.isCancelled { return }
            app.handle(error)
            // Filters are decoration: the list still loads, by the tournament's own
            // age groups, with no counts.
            today = deviceToday
            ageGroups = fallbackAgeGroups
            if ageGroupId == nil { ageGroupId = tournament.ageGroups.first?.id }
        }
        started = true
        if ageGroupId == nil { self.error = "This tournament has no age groups yet." }
    }

    /// The age group's filters: its days, groups, stages and conferences.
    private func loadFilters(force: Bool) async {
        guard let key = filtersKey, force || filtersLoaded != key else { return }
        do {
            let f = try await app.client.tournamentFilters(id: tournament.id, ageGroupId: key.age, onDate: key.onDate)
            guard !Task.isCancelled, ageGroupId == key.age else { return }
            filters = f
            if let serverToday = f.today { today = serverToday }
            if !f.ageGroups.isEmpty && f.facetsAvailable { ageGroups = mergeAgeCounts(ageGroups, f.ageGroups) }
            // Settling on the day it was asked for asks again for nothing.
            filtersLoaded = key
            let picked = FestSchedule.pickDefaultDay(f.days, today: today, wanted: day)
            if picked != day { day = picked }
        } catch {
            guard !Task.isCancelled, ageGroupId == key.age else { return }
            app.handle(error)
            // A failed refresh keeps what is on screen; after an age change the old
            // age's filters are dropped.
            if filtersAge != key.age { filters = nil }
        }
        filtersAge = key.age
    }

    /// The first page for (age, day, selection) or a team. A refresh keeps the rows
    /// on screen until the new page lands; anything else clears them.
    private func loadFirstPage(force: Bool) async {
        guard let key = pageKey, force || loadedKey != key else { return }
        if loadedKey != key {
            matches = []
            total = 0
        }
        loading = true
        error = nil
        do {
            let page = try await app.client.festPage(tournamentId: tournament.id, key: key, groups: filters?.groups,
                                                     offset: 0)
            guard pageKey == key else { return }
            matches = page.matches
            total = page.total
            nextOffset = FestSchedule.pageSize
            loadedKey = key
        } catch {
            guard pageKey == key, !Task.isCancelled else { return }
            app.handle(error)
            if loadedKey != key { self.error = error.displayMessage }
        }
        loading = false
    }

    private func loadMore() {
        guard let key = loadedKey, !loadingMore else { return }
        loadingMore = true
        Task {
            defer { loadingMore = false }
            do {
                let page = try await app.client.festPage(tournamentId: tournament.id, key: key,
                                                         groups: filters?.groups, offset: nextOffset)
                guard loadedKey == key else { return }
                matches = FestSchedule.appendPage(matches, page.matches)
                total = page.total
                nextOffset += FestSchedule.pageSize
            } catch {
                app.handle(error)
            }
        }
    }

    private func refresh() async {
        if !started { await start() }
        await loadFilters(force: true)
        await loadFirstPage(force: true)
        await loadMotd(force: true)
    }

    private func loadMotd(force: Bool) async {
        guard let key = motdKey, force || motdLoaded != key else { return }
        do {
            let response = try await app.client.tournamentMotd(tournamentId: key.tournament, date: key.day)
            guard !Task.isCancelled, motdKey == key else { return }
            motdPicks = response.picks
            motdLoaded = key
        } catch {
            // No banner, never an error: what is on screen stays.
            if !Task.isCancelled { app.handle(error) }
        }
    }

    /// The counts the per-age request carries, merged into the full age list.
    private func mergeAgeCounts(_ all: [FilterAgeGroup], _ fresh: [FilterAgeGroup]) -> [FilterAgeGroup] {
        guard !all.isEmpty else { return fresh }
        let byId = Dictionary(fresh.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return all.map { byId[$0.id] ?? $0 }
    }
}

// MARK: - Header controls

private struct AgeGroupMenu: View {
    let ageGroups: [FilterAgeGroup]
    let selectedId: Int?
    let onSelect: (Int) -> Void

    var body: some View {
        Menu {
            ForEach(ageGroups) { age in
                Button(label(age)) { onSelect(age.id) }
            }
        } label: {
            HStack(spacing: 4) {
                Text(ageGroups.first { $0.id == selectedId }?.name ?? "Age group")
                Image(systemName: "chevron.down").font(.caption)
            }
        }
        .buttonStyle(.bordered)
        .disabled(ageGroups.isEmpty)
        .accessibilityLabel("Age group")
    }

    /// Nil is "not counted": no number, never "(0)".
    private func label(_ age: FilterAgeGroup) -> String {
        age.matches.map { "\(age.name) (\($0))" } ?? age.name
    }
}

private struct DayStrip: View {
    let days: [FilterDay]
    let selected: String?
    let today: String?
    let onSelect: (String) -> Void

    var body: some View {
        HStack(spacing: 0) {
            arrow("chevron.left", "Previous day", FestSchedule.adjacentDay(days, selected, step: -1))
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(days, id: \.date) { DayChipView(day: $0, selected: $0.date == selected,
                                                                isToday: $0.date == today, onSelect: onSelect) }
                    }
                }
                .onAppear { scroll(proxy, animated: false) }
                .onChange(of: selected) { scroll(proxy, animated: true) }
            }
            arrow("chevron.right", "Next day", FestSchedule.adjacentDay(days, selected, step: 1))
        }
    }

    private func arrow(_ icon: String, _ label: String, _ target: String?) -> some View {
        Button(label, systemImage: icon) { if let target { onSelect(target) } }
            .labelStyle(.iconOnly)
            .frame(width: 36, height: 44)
            .disabled(target == nil)
    }

    private func scroll(_ proxy: ScrollViewProxy, animated: Bool) {
        guard let selected else { return }
        if animated {
            withAnimation { proxy.scrollTo(selected, anchor: .center) }
        } else {
            proxy.scrollTo(selected, anchor: .center)
        }
    }
}

private struct DayChipView: View {
    let day: FilterDay
    let selected: Bool
    let isToday: Bool
    let onSelect: (String) -> Void

    var body: some View {
        let chip = FestSchedule.dayChip(day.date)
        Button { onSelect(day.date) } label: {
            VStack(spacing: 1) {
                Text(isToday ? "Today" : chip.weekday).font(.caption2.weight(isToday ? .bold : .regular))
                Text("\(chip.month) \(chip.day)").font(.caption.weight(.semibold))
                if let count = day.count {
                    Text("\(count)").font(.caption2).foregroundStyle(selected ? Color.white.opacity(0.8) : .secondary)
                }
            }
            .frame(minWidth: 52)
            .padding(.vertical, 4)
        }
        .buttonStyle(.borderedProminent)
        .tint(selected ? .mtBrand500 : Color(.secondarySystemFill))
        .foregroundStyle(selected ? .white : .primary)
        .id(day.date)
        .accessibilityLabel(accessibility)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var accessibility: String {
        var text = FestSchedule.formatDayLong(day.date)
        if isToday { text += ", today" }
        if let count = day.count { text += ", \(count) matches" }
        return text
    }
}

/// A horizontally scrolling row of chips.
struct ChipRow<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) { content }.padding(.horizontal)
        }
    }
}

/// A selectable capsule.
struct Chip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(title, action: action)
            .font(.subheadline)
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .tint(selected ? .mtBrand500 : Color(.secondarySystemFill))
            .foregroundStyle(selected ? .white : .primary)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Match list

private struct FestMatchList: View {
    let matches: [TournamentMatch]
    /// Day headers, then slots: a team's schedule, or no day strip.
    let byDay: Bool
    let zone: TimeZone
    let showing: String?
    let loadingMore: Bool
    let loadMore: () -> Void
    var motds: [TournamentMotd] = []
    /// Every picked match, to mark its row.
    var motdIds: Set<Int> = []
    var motdShowAge = false

    var body: some View {
        // A club's schedule can span its age groups: then say which.
        let showAge = FestSchedule.mixesAgeGroups(matches)
        List {
            motdRows
            if byDay {
                ForEach(FestSchedule.byDay(matches)) { day in
                    Section {
                        ForEach(FestSchedule.timeSlots(day.matches, zone: zone)) { slot in
                            Text(slot.label ?? "Time TBD")
                                .font(.subheadline.bold())
                                .foregroundStyle(Color.accentColor)
                                .accessibilityAddTraits(.isHeader)
                            rows(slot.matches, showAge: showAge)
                        }
                    } header: {
                        Text(FestSchedule.formatDayLong(day.date).isEmpty ? "Date TBD"
                             : FestSchedule.formatDayLong(day.date))
                    }
                }
            } else {
                ForEach(FestSchedule.timeSlots(matches, zone: zone)) { slot in
                    Section(slot.label ?? "Time TBD") { rows(slot.matches, showAge: showAge) }
                }
            }
            if let showing { footer(showing) }
        }
        .listStyle(.plain)
    }

    /// The day's Match of the Day strips scroll with the list, so a stack of one
    /// per stage never pins the first screen.
    private var motdRows: some View {
        ForEach(motds, id: \.key) { pick in
            FestMotdBanner(pick: pick, live: matches.first { $0.id == pick.match.id }, showAge: motdShowAge)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12))
        }
    }

    private func rows(_ matches: [TournamentMatch], showAge: Bool) -> some View {
        ForEach(matches) { match in
            NavigationLink(value: MatchRoute(id: match.id)) {
                FestMatchRow(match: match, zone: zone, showAge: showAge, isMotd: motdIds.contains(match.id))
            }
        }
    }

    private func footer(_ showing: String) -> some View {
        VStack(spacing: 8) {
            Text(showing).font(.caption).foregroundStyle(.secondary)
            if loadingMore {
                ProgressView()
            } else {
                Button("Load More", action: loadMore).buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .listRowSeparator(.hidden)
    }
}

/// Teams and score, a status badge (kickoff in venue time), then age (when the list
/// mixes ages), stage, pitch and penalties.
private struct FestMatchRow: View {
    let match: TournamentMatch
    let zone: TimeZone
    let showAge: Bool
    var isMotd = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if isMotd { FestMotdMarker() }
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    side(match.homeTeam, match.homeScore, winner: wins(match.homeScore, match.awayScore))
                    side(match.awayTeam, match.awayScore, winner: wins(match.awayScore, match.homeScore))
                }
                FestStatusBadge(match: match, zone: zone)
            }
            if !meta.isEmpty {
                Text(meta).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func wins(_ a: Int?, _ b: Int?) -> Bool {
        guard let a, let b else { return false }
        return a > b
    }

    private func side(_ ref: TournamentTeamRef?, _ score: Int?, winner: Bool) -> some View {
        let name = ref?.name.isEmpty == false ? ref!.name : "TBD"
        return HStack(spacing: 8) {
            ClubBadge(name: name, size: 22)
            Text(name).fontWeight(winner ? .bold : .regular).lineLimit(1)
            Spacer(minLength: 4)
            if let score {
                Text("\(score)").font(.body.monospacedDigit().bold()).frame(minWidth: 24, alignment: .trailing)
            }
        }
    }

    private var meta: String {
        let age = showAge ? match.ageGroup?.name : nil
        let pens = match.hasPenalties ? "Pens \(match.homePenaltyScore!)–\(match.awayPenaltyScore!)" : nil
        let location = match.location?.trimmingCharacters(in: .whitespaces).isEmpty == false ? match.location : nil
        return [age, FestSchedule.stageLine(match), location, pens].compactMap { $0 }.joined(separator: "  ·  ")
    }
}

private struct FestStatusBadge: View {
    let match: TournamentMatch
    let zone: TimeZone

    var body: some View {
        TimelineView(.everyMinute) { context in badge(now: context.date) }
    }

    private func badge(now: Date) -> some View {
        let live = FestSchedule.state(match) == .live
        return Text(text(now: now))
            .font(.caption2.bold())
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(live ? AnyShapeStyle(Color.mtDangerSolid) : AnyShapeStyle(HierarchicalShapeStyle.quaternary),
                        in: RoundedRectangle(cornerRadius: 6))
            .foregroundStyle(live ? AnyShapeStyle(Color.white) : AnyShapeStyle(HierarchicalShapeStyle.secondary))
    }

    /// Before kickoff the time; then In Progress / Awaiting score / Not reported (SB-1976).
    private func text(now: Date) -> String {
        switch FestSchedule.state(match) {
        case .live: "LIVE"
        case .final: "FT"
        case .scheduled:
            match.phase(now: now, zone: zone)?.label
                ?? FestSchedule.formatKickoff(match.scheduledKickoff, zone: zone) ?? "TBD"
        case .other: match.status.rawValue.prefix(1).uppercased() + match.status.rawValue.dropFirst()
        }
    }
}

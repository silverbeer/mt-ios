import SwiftUI
import MTKit

/// The MT Power Rating list (web SB-1809). National under tiers when the run can be compared
/// nationally, otherwise one list per conference, never mixed together.
struct PowerRatingList: View {
    @Environment(AppModel.self) private var app
    @AppStorage("ranking.age") private var age = Rankings.ageGroups[0]
    @AppStorage("ranking.listing") private var wantedListing: PowerRating.Listing = .homegrown
    /// nil lets the API pick.
    @State private var wantedView: PowerRating.ListView?
    @State private var wantedConference: String?
    @State private var state: Loadable<PowerRatingResult> = .idle
    @State private var loaded: Request?
    @State private var showsHow = false
    #if DEBUG
    @State private var debugTeam: PowerRatingRoute?
    @State private var debugOpened = false
    #endif

    private struct Request: Hashable {
        let age: String
        let listing: PowerRating.Listing
        let view: PowerRating.ListView?
    }

    private var listing: PowerRating.Listing { PowerRating.listing(wantedListing, ageGroup: age) }
    private var request: Request { Request(age: age, listing: listing, view: wantedView) }

    var body: some View {
        List {
            Section {
                RatingAgePicker(age: $age)
                filters
            }
            content
        }
        .refreshable { await load() }
        .task(id: request) { await load() }
        .sheet(isPresented: $showsHow) { PowerRatingHowItWorks() }
        #if DEBUG
        // `-MTRatingTeam 19` opens a team's details, `-MTRatingHow YES` the explanation (simulator screenshots).
        .navigationDestination(item: $debugTeam) { PowerRatingTeamView(route: $0) }
        .onAppear {
            if debugOpened { return }
            debugOpened = true
            let id = UserDefaults.standard.integer(forKey: "MTRatingTeam")
            if id > 0 { debugTeam = PowerRatingRoute(id: id, name: "Team", ageGroup: age) }
            if UserDefaults.standard.bool(forKey: "MTRatingHow") { showsHow = true }
        }
        #endif
    }

    @ViewBuilder private var filters: some View {
        if PowerRating.proListAgeGroups.contains(age) {
            Picker("List", selection: $wantedListing) {
                ForEach(PowerRating.Listing.allCases, id: \.self) { Text($0.title).tag($0) }
            }
        }
        // A run that can't be compared nationally has the conference lists only.
        if let result = state.value, result.publication?.national == true {
            Picker("View", selection: Binding(get: { result.servedView }, set: { wantedView = $0 })) {
                ForEach(PowerRating.ListView.allCases, id: \.self) { Text($0.title).tag($0) }
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch state {
        case .idle, .loading:
            Section { ProgressView().frame(maxWidth: .infinity) }
        case .failed(let message):
            Section {
                ContentUnavailableView {
                    Label("Power Rating Unavailable", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(message)
                } actions: {
                    Button("Try Again") { Task { await load() } }
                }
            }
        case .loaded(let result):
            // No run yet is an answer, not a failure.
            if result.isEmpty {
                Section {
                    ContentUnavailableView("No Power Rating Yet", systemImage: "chart.bar",
                                           description: result.reason.map(Text.init))
                }
            } else {
                list(result)
            }
        }
    }

    @ViewBuilder private func list(_ result: PowerRatingResult) -> some View {
        let conference = result.servedView == .conference ? result.conference(wanted: wantedConference) : nil
        Section { about(result) }
        if result.servedView == .national {
            ForEach(PowerRating.groups(result.teams ?? [], tiers: result.tiers ?? [])) { group in
                Section {
                    rows(group.rows, result) { $0.rank }
                } header: {
                    Text([group.label, group.hint].compactMap { $0 }.joined(separator: " · ")).textCase(nil)
                }
            }
        } else {
            conferenceList(result, conference)
        }
        unranked(result, conference)
    }

    private func about(_ result: PowerRatingResult) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                if let updated = PowerRating.updated(result.run?.computedAt) {
                    Text("Updated \(updated)").font(.subheadline.weight(.medium))
                }
                Spacer()
                Button("How it works") { showsHow = true }
                    .font(.subheadline)
                    .buttonStyle(.borderless)
            }
            if let note = result.coverage?.note, !note.isEmpty {
                Text(note).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private func conferenceList(_ result: PowerRatingResult, _ conference: String?) -> some View {
        let teams = result.rows(in: conference)
        Section {
            if let conferences = result.conferences, !conferences.isEmpty {
                Picker("Conference", selection: Binding(get: { conference }, set: { wantedConference = $0 })) {
                    ForEach(conferences, id: \.self) { Text($0).tag(Optional($0)) }
                }
            }
            if let reason = result.publication?.reason {
                Text("Not yet comparable nationally: \(reason)").font(.footnote).foregroundStyle(.secondary)
            }
        }
        Section {
            if teams.isEmpty {
                Text("No team in this conference has \(result.minMatches) matches yet").foregroundStyle(.secondary)
            } else {
                rows(teams, result) { $0.conferenceRank }
            }
        }
    }

    private func rows(_ teams: [PowerRatingRow], _ result: PowerRatingResult,
                      rank: @escaping (PowerRatingRow) -> Int?) -> some View {
        ForEach(teams) { row in
            NavigationLink(value: PowerRatingRoute(id: row.teamId, name: row.team, ageGroup: result.ageGroup ?? age)) {
                PowerRatingRowView(row: row, rank: rank(row), hasEarlierRun: result.movementSince != nil)
            }
        }
    }

    @ViewBuilder private func unranked(_ result: PowerRatingResult, _ conference: String?) -> some View {
        let teams = result.unrankedRows(in: conference)
        if !teams.isEmpty {
            Section {
                ForEach(teams) { row in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.team).lineLimit(2)
                        Text(PowerRating.conferenceLabel(row.conference, registered: row.registeredDivision)
                             + " · \(row.mp) of \(row.needed ?? result.minMatches) matches")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            } header: {
                Text("Not ranked yet — under \(result.minMatches) matches").textCase(nil)
            }
        }
    }

    private func load() async {
        let request = request
        // Another age group's teams must not sit under this one's name while it loads.
        if loaded != request { state = .loading }
        do {
            let result = try await app.client.powerRating(ageGroup: request.age, listing: request.listing,
                                                          view: request.view)
            guard !Task.isCancelled else { return }
            state = .loaded(result)
            loaded = request
        } catch {
            if Task.isCancelled { return }
            app.handle(error)
            state = .failed(error.displayMessage)
            loaded = nil
        }
    }
}

/// Place · badge · name over conference and record · rating over the week's movement.
private struct PowerRatingRowView: View {
    let row: PowerRatingRow
    let rank: Int?
    let hasEarlierRun: Bool

    private var movement: PowerRating.Change? {
        PowerRating.movement(rankChange: row.rankChange, ratingChange: row.ratingChange, hasEarlierRun: hasEarlierRun)
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(rank.map(String.init) ?? "—")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 32, alignment: .trailing)
            ClubBadge(name: row.team)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.team).lineLimit(2)
                Text(PowerRating.rowLine(row)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                badges
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 2) {
                Text(PowerRating.number(row.rating)).font(.subheadline.monospacedDigit().weight(.semibold))
                if let movement {
                    Text(movement.text)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(Color.mtChange(movement.direction))
                        .accessibilityLabel(movement.spoken)
                }
            }
            .fixedSize()
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var badges: some View {
        let badges = PowerRating.badges(row.badges)
        if !badges.isEmpty {
            HStack(spacing: 4) {
                ForEach(badges) { badge in
                    Text(badge.label)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                        .background(Color(.secondarySystemFill), in: RoundedRectangle(cornerRadius: 3))
                }
            }
        }
    }
}

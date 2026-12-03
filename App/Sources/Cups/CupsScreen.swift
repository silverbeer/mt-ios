import SwiftUI
import MTKit

/// Cups tab: a season's tournaments (Android SB-324, SB-339). A row opens the
/// tournament; tournaments too large for the detail endpoint get their own view.
struct CupsScreen: View {
    @Environment(AppModel.self) private var app
    @State private var seasons: [Season] = []
    @AppStorage("cups.seasonId") private var seasonId: Int = 0
    @State private var state: Loadable<[TournamentSummary]> = .idle

    #if DEBUG
    @State private var debugTournament: TournamentSummary?
    #endif

    private var season: Season? { seasons.first { $0.id == seasonId } }

    var body: some View {
        LoadableView(state: state, retry: load) { tournaments in
            if tournaments.isEmpty {
                ContentUnavailableView("No Tournaments", systemImage: "trophy",
                                       description: Text("No tournaments in \(season?.name ?? "this season")."))
            } else {
                List(tournaments) { tournament in
                    NavigationLink(value: tournament) { TournamentRow(tournament: tournament) }
                }
                .listStyle(.plain)
            }
        }
        .refreshable { await load() }
        .task(id: seasonId) { await load() }
        .navigationTitle("Cups")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if seasons.count > 1 {
                ToolbarItem(placement: .topBarTrailing) {
                    Picker("Season", selection: $seasonId) {
                        ForEach(seasons) { Text($0.name).tag($0.id) }
                    }
                    .pickerStyle(.menu)
                }
            }
        }
        .navigationDestination(for: TournamentSummary.self) { TournamentView(tournament: $0) }
        #if DEBUG
        // `-MTTournament <id>` opens that tournament (simulator screenshots).
        .navigationDestination(item: $debugTournament) { TournamentView(tournament: $0) }
        .onChange(of: state.value) { _, list in
            let id = UserDefaults.standard.integer(forKey: "MTTournament")
            guard debugTournament == nil, id > 0 else { return }
            debugTournament = list?.first { $0.id == id }
        }
        #endif
    }

    private func load() async {
        if state.value == nil { state = .loading }
        do {
            if seasons.isEmpty {
                seasons = try await app.client.seasons()
                // A remembered season that no longer exists falls back to the current one.
                if season == nil, let current = SeasonPick.current(seasons) {
                    seasonId = current.id
                    return  // the task restarts for the new id
                }
            }
            state = .loaded(try await app.client.tournaments(seasonId: seasonId == 0 ? nil : seasonId))
        } catch is CancellationError {
        } catch {
            app.handle(error)
            state = .failed(error.displayMessage)
        }
    }
}

private struct TournamentRow: View {
    let tournament: TournamentSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(tournament.name).font(.headline)
            if let line = AnnouncementDraw.line(tournament) {
                Label(line, systemImage: "megaphone.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
            }
            Text(details).font(.subheadline).foregroundStyle(.secondary)
            if !tournament.ageGroups.isEmpty {
                Text(tournament.ageGroups.map(\.name).joined(separator: ", "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    private var details: String {
        [tournament.dateRange, tournament.location, "\(tournament.matchCount) matches"]
            .compactMap { $0 }
            .joined(separator: " · ")
    }
}

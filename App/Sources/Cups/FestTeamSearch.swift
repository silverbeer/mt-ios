import SwiftUI
import MTKit

/// "Find a club or team" in a large tournament (Android FestTeamSearch, SB-1886).
/// Picking one hands the team back; the Fest view then shows its whole schedule.
struct FestTeamSearch: View {
    let tournamentId: Int
    let onPick: (TournamentTeam) -> Void
    let onClose: () -> Void
    @Environment(AppModel.self) private var app
    @State private var text = ""
    @State private var results: [TournamentTeam]?
    @State private var failed = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            field
            status
        }
        .padding(.horizontal)
        .task(id: text) { await search() }
        .onAppear { focused = true }
    }

    private var field: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Find a club or team", text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($focused)
            Button("Close search", systemImage: "xmark.circle.fill", action: onClose)
                .labelStyle(.iconOnly)
                .foregroundStyle(.secondary)
        }
        .padding(8)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
    }

    @ViewBuilder private var status: some View {
        if failed {
            Hint(text: "Couldn't search teams")
        } else if let results {
            if results.isEmpty {
                Hint(text: "No teams match \"\(text.trimmingCharacters(in: .whitespaces))\"")
            } else {
                resultList(results)
            }
        } else if !text.trimmingCharacters(in: .whitespaces).isEmpty {
            Hint(text: "Type at least \(FestTeams.minQuery) letters")
        }
    }

    private func resultList(_ teams: [TournamentTeam]) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(teams) { team in
                    Button { onPick(team) } label: { TeamResultRow(team: team) }
                        .buttonStyle(.plain)
                    Divider()
                }
            }
        }
        .frame(maxHeight: 320)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10))
    }

    private func search() async {
        guard let query = FestTeams.query(text) else {
            results = nil
            failed = false
            return
        }
        // Typing restarts this task, cancelling the wait.
        do { try await Task.sleep(for: FestTeams.debounce) } catch { return }
        do {
            let teams = try await app.client.tournamentTeams(id: tournamentId, q: query, limit: FestTeams.limit)
            guard !Task.isCancelled else { return }
            results = teams
            failed = false
        } catch {
            guard !Task.isCancelled else { return }
            app.handle(error)
            failed = true
        }
    }
}

private struct TeamResultRow: View {
    let team: TournamentTeam

    var body: some View {
        HStack(spacing: 8) {
            ClubBadge(name: team.name, size: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(team.name).lineLimit(1)
                let subtitle = FestTeams.subtitle(team)
                if !subtitle.isEmpty {
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }
}

private struct Hint: View {
    let text: String

    var body: some View {
        Text(text).font(.caption).foregroundStyle(.secondary).padding(.vertical, 4)
    }
}

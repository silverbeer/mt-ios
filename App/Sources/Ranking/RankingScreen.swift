import SwiftUI
import MTKit

/// Ranking tab: cross-conference team stat boards (Android SB-1902, web SB-1785).
/// One board at a time; teams under the minimum matches listed once below it.
/// Top scorers stay in My Club → Stats (SB-1281).
struct RankingScreen: View {
    @Environment(AppModel.self) private var app
    @AppStorage("ranking.age") private var age = Rankings.ageGroups[0]
    @AppStorage("ranking.board") private var boardKey = ""
    @State private var state: Loadable<LeaderboardsResult> = .idle
    @State private var showsNote = false

    var body: some View {
        List {
            Section {
                PowerRatingNote()
                Picker("Age group", selection: $age) {
                    ForEach(Rankings.ageGroups, id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            content
        }
        .refreshable { await load() }
        .task(id: age) { await load() }
        .navigationTitle("Ranking")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private var content: some View {
        switch state {
        case .idle, .loading:
            Section { ProgressView().frame(maxWidth: .infinity) }
        case .failed:
            Section {
                ContentUnavailableView {
                    Label("Leaderboards Unavailable", systemImage: "exclamationmark.triangle")
                } description: {
                    Text("Leaderboards are unavailable right now.")
                } actions: {
                    Button("Try Again") { Task { await load() } }
                }
            }
        case .loaded(let result):
            if Rankings.isEmpty(result) {
                Section {
                    ContentUnavailableView("No Results Yet", systemImage: "chart.bar",
                                           description: result.reason.map(Text.init))
                }
            } else {
                loaded(result)
            }
        }
    }

    @ViewBuilder private func loaded(_ result: LeaderboardsResult) -> some View {
        let boards = Rankings.boards(result)
        Section {
            coverage(result)
        }
        if let board = Rankings.resolveBoard(boards, wanted: boardKey) {
            Section {
                if board.rows.isEmpty {
                    Text("No team qualifies yet").foregroundStyle(.secondary)
                } else {
                    ForEach(Array(board.rows.enumerated()), id: \.offset) { index, row in
                        NavigationLink(value: route(row, result)) {
                            BoardRow(rank: Rankings.rankLabel(board.rows, index), row: row,
                                     value: Rankings.formatValue(board, row))
                        }
                    }
                }
            } header: {
                Picker("Board", selection: Binding(get: { board.key }, set: { boardKey = $0 })) {
                    ForEach(boards) { Text($0.title).tag($0.key) }
                }
                .pickerStyle(.menu)
                .textCase(nil)
            }
        }
        if result.unrankedCount > 0 {
            let rows = result.unranked ?? []
            Section {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    NavigationLink(value: route(row, result)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.team.name).lineLimit(2)
                            Subline(row: row)
                        }
                    }
                }
            } header: {
                Text(Rankings.unrankedTitle(minGp: result.coverage?.minGp ?? 6, count: result.unrankedCount))
                    .textCase(nil)
            } footer: {
                if let more = Rankings.unrankedMore(count: result.unrankedCount, shown: rows.count) { Text(more) }
            }
        }
    }

    private func coverage(_ result: LeaderboardsResult) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let line = Rankings.coverageLine(result, selectedAge: age) {
                Text(line).font(.subheadline.weight(.medium))
            }
            Text(Rankings.notARanking).font(.footnote).foregroundStyle(.secondary)
            if let note = result.coverage?.note, !note.isEmpty {
                DisclosureGroup("How these boards work", isExpanded: $showsNote) {
                    Text(note).font(.footnote).foregroundStyle(.secondary)
                }
                .font(.footnote)
            }
        }
    }

    private func route(_ row: LeaderRow, _ result: LeaderboardsResult) -> TeamRoute {
        TeamRoute(id: row.team.id, name: row.team.name,
                  ageGroup: result.ageGroup.map { NamedRef(id: $0.id, name: $0.name) })
    }

    private func load() async {
        if state.value == nil { state = .loading }
        do {
            state = .loaded(try await app.client.leaderboards(ageGroup: age))
        } catch is CancellationError {
        } catch {
            app.handle(error)
            state = .failed(error.displayMessage)
        }
    }
}

/// Rank · badge · name over club · conference · MP · value. The value always fits (SB-1795).
private struct BoardRow: View {
    let rank: String
    let row: LeaderRow
    let value: String

    var body: some View {
        HStack(spacing: 8) {
            Text(rank)
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 32, alignment: .trailing)
            ClubBadge(name: row.team.clubName ?? row.team.name)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.team.name).lineLimit(2)
                Subline(row: row)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(value)
                .font(.subheadline.monospacedDigit().weight(.semibold))
                .frame(minWidth: 52, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct Subline: View {
    let row: LeaderRow

    var body: some View {
        HStack(spacing: 4) {
            if let club = Rankings.clubPrefix(row) { Text("\(club) ·").lineLimit(1) }
            if let conference = Rankings.conference(row) {
                Text(conference).lineLimit(1)
            } else {
                Text("No Homegrown conference")
                    .padding(.horizontal, 4)
                    .background(Color(.secondarySystemFill), in: RoundedRectangle(cornerRadius: 3))
                    .lineLimit(1)
            }
            Text("· \(Rankings.matchesPlayed(row))").lineLimit(1).layoutPriority(1)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

/// SB-1803: the Power Rating is announced before it ships; the wording promises only the approved design.
private struct PowerRatingNote: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text("COMING SOON")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(.purple.opacity(0.15), in: RoundedRectangle(cornerRadius: 3))
                    .foregroundStyle(.purple)
                Text("Power Rating").font(.subheadline.weight(.semibold))
            }
            Text("One rating for every Homegrown team from U15 to U19, built from results and opponent strength. "
                 + "It appears once MLS NEXT Fest results connect the conferences.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

import SwiftUI
import MTKit

/// The Conferences view of a large tournament (web SB-1971): conference vs
/// conference of one league, each conference treated like a team. The server
/// computes it, so it covers every match, not just the loaded page.
struct ConferenceStandingsView: View {
    let tournamentId: Int
    let ageGroups: [FilterAgeGroup]
    @Environment(AppModel.self) private var app

    @State private var league: ConferenceLeague
    @State private var ageGroupId: Int?
    @State private var data: ConferenceStandings?
    @State private var loadedKey: Key?
    @State private var loading = false
    @State private var error: String?

    private struct Key: Hashable {
        var league: ConferenceLeague
        var age: Int?
    }

    init(tournamentId: Int, ageGroups: [FilterAgeGroup], initialAgeGroupId: Int?, initialLeague: String?) {
        self.tournamentId = tournamentId
        self.ageGroups = ageGroups
        _league = State(initialValue: ConferenceLeague.initial(listLeague: initialLeague))
        _ageGroupId = State(initialValue: initialAgeGroupId)
    }

    private var key: Key { Key(league: league, age: ageGroupId) }

    var body: some View {
        VStack(spacing: 8) {
            Picker("League", selection: $league) {
                ForEach(ConferenceLeague.allCases) { Text($0.short).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            if !ageGroups.isEmpty {
                ChipRow {
                    Chip(title: "All ages", selected: ageGroupId == nil) { ageGroupId = nil }
                    ForEach(ageGroups) { age in
                        Chip(title: age.name, selected: ageGroupId == age.id) { ageGroupId = age.id }
                    }
                }
            }
            content.frame(maxHeight: .infinity)
        }
        .padding(.top, 8)
        .task(id: key) { await load(key) }
    }

    @ViewBuilder private var content: some View {
        if let error, data == nil || loadedKey != key {
            ContentUnavailableView {
                Label("Couldn't load conference standings", systemImage: "exclamationmark.triangle")
            } description: {
                Text(error)
            } actions: {
                Button("Try Again") { Task { await load(key) } }
            }
        } else if let data {
            if data.conferences.isEmpty {
                ContentUnavailableView("No Conferences", systemImage: "tablecells",
                                       description: Text("No \(data.label) conferences play \(ageText) at this tournament."))
            } else {
                ConferenceTable(standings: data, league: league)
                    .opacity(loading ? 0.6 : 1)
                    .refreshable { await load(key) }
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var ageText: String {
        ageGroups.first { $0.id == ageGroupId }.map { "at \($0.name)" } ?? "in any age group"
    }

    private func load(_ key: Key) async {
        loading = true
        error = nil
        do {
            let result = try await app.client.conferenceStandings(tournamentId: tournamentId, league: key.league,
                                                                  ageGroupId: key.age, teamId: app.profile?.teamId)
            // Only the newest choice may land.
            guard key == self.key else { return }
            data = result
            loadedKey = key
        } catch {
            guard key == self.key, !Task.isCancelled else { return }
            app.handle(error)
            self.error = error.displayMessage
        }
        loading = false
    }
}

/// # · Conference · MP W D L GD PPG, then the coverage sentence.
private struct ConferenceTable: View {
    let standings: ConferenceStandings
    let league: ConferenceLeague

    var body: some View {
        List {
            Section {
                ForEach(Array(standings.conferences.enumerated()), id: \.element.id) { index, row in
                    ConferenceRowView(row: row, rank: ConferenceStandings.rankLabel(row, index: index),
                                      name: ConferenceStandings.shortName(row.name, league: league),
                                      mine: row.id == standings.teamConferenceId)
                }
            } header: {
                ConferenceHeaderRow()
            } footer: {
                Text(standings.coverage.sentence(label: standings.label))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .listStyle(.plain)
    }
}

private enum ConferenceColumns {
    static let rank: CGFloat = 22
    static let stat: CGFloat = 26
    static let ppg: CGFloat = 40
    static let stats = ["MP", "W", "D", "L", "GD"]
}

private struct ConferenceHeaderRow: View {
    var body: some View {
        HStack(spacing: 4) {
            Text("#").frame(width: ConferenceColumns.rank)
            Text("Conference").frame(maxWidth: .infinity, alignment: .leading)
            ForEach(ConferenceColumns.stats, id: \.self) { Text($0).frame(width: ConferenceColumns.stat) }
            Text("PPG").frame(width: ConferenceColumns.ppg, alignment: .trailing)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
    }
}

private struct ConferenceRowView: View {
    let row: ConferenceRow
    let rank: String
    let name: String
    let mine: Bool

    var body: some View {
        HStack(spacing: 4) {
            Text(rank).foregroundStyle(.secondary).frame(width: ConferenceColumns.rank)
            HStack(spacing: 4) {
                Text(name).fontWeight(mine ? .semibold : .regular).lineLimit(1)
                if mine {
                    Text("YOURS").font(.caption2.bold()).foregroundStyle(Color.accentColor)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(Array(stats.enumerated()), id: \.offset) { _, value in
                Text(value).foregroundStyle(.secondary).frame(width: ConferenceColumns.stat)
            }
            Text(row.ppgText).bold().frame(width: ConferenceColumns.ppg, alignment: .trailing)
        }
        .font(.subheadline.monospacedDigit())
        .listRowBackground(mine ? Color.accentColor.opacity(0.12) : nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibility)
    }

    private var stats: [String] { ["\(row.mp)", "\(row.w)", "\(row.d)", "\(row.l)", row.gdText] }

    private var accessibility: String {
        var text = rank.isEmpty ? name : "\(rank). \(name)"
        if mine { text += ", your conference" }
        text += ". \(row.mp) played, \(row.w) won, \(row.d) drawn, \(row.l) lost, goal difference \(row.gdText)"
        text += row.ppg == nil ? ", no points per game yet" : ", \(row.ppgText) points per game"
        return text
    }
}

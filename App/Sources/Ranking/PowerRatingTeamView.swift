import Charts
import SwiftUI
import MTKit

struct PowerRatingRoute: Hashable {
    let id: Int
    let name: String
    /// "U15": the API takes the name.
    let ageGroup: String
}

/// Why a team is rated where it is (web SB-1810, SB-2145): the results that moved it most, every
/// rated match and the sum behind the number, what didn't count, its schedule and its history.
struct PowerRatingTeamView: View {
    let route: PowerRatingRoute
    @Environment(AppModel.self) private var app
    @Environment(LeagueFilter.self) private var filter
    @State private var state: Loadable<PowerRatingTeam> = .idle
    @State private var showsLedger = false

    var body: some View {
        LoadableView(state: state, retry: load) { team in
            List {
                if team.inRun {
                    details(team)
                } else {
                    Section { Text(team.reason ?? "No rated match yet.").foregroundStyle(.secondary) }
                }
                Section { NavigationLink("View Fixtures", value: teamRoute(team)) }
            }
        }
        .navigationTitle("\(state.value?.team ?? route.name) \(route.ageGroup)")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load() }
        .task { await load() }
        // For the age group's id: the rating answers with names only.
        .task { if !filter.isLoaded { try? await filter.load(using: app.client) } }
    }

    private func teamRoute(_ team: PowerRatingTeam) -> TeamRoute {
        TeamRoute(id: route.id, name: team.team ?? route.name,
                  ageGroup: filter.ageGroups.first { $0.name == route.ageGroup }
                    .map { NamedRef(id: $0.id, name: $0.name) })
    }

    @ViewBuilder private func details(_ team: PowerRatingTeam) -> some View {
        Section { PowerRatingHeader(team: team) }
        Section("Results that moved it most") {
            let movers = team.biggestMovers ?? []
            if movers.isEmpty { Text("No rated match yet.").foregroundStyle(.secondary) }
            ForEach(movers) { LineView(line: PowerRating.mover($0)) }
        }
        ledger(team)
        if let unrated = team.unrated, !unrated.isEmpty {
            Section("Didn't count · \(unrated.count)") {
                ForEach(unrated) { LineView(line: PowerRating.unratedRow($0)) }
            }
        }
        if let schedule = PowerRating.schedule(team.sos, conference: team.conference) {
            Section("Strength of schedule") { Text(schedule).font(.subheadline) }
        }
        if let history = team.history, !history.isEmpty {
            Section("Rating over time") { PowerRatingHistory(history: history) }
        }
        let badges = PowerRating.badges(team.badges ?? [])
        if !badges.isEmpty {
            Section {
                ForEach(badges) { Text($0.explanation).font(.footnote).foregroundStyle(.secondary) }
            }
        }
    }

    @ViewBuilder private func ledger(_ team: PowerRatingTeam) -> some View {
        if let moves = team.deltas, !moves.isEmpty {
            Section {
                DisclosureGroup("Every match · \(moves.count)", isExpanded: $showsLedger) {
                    Text("Oldest first. Each match moves the rating by how far the result beat or missed what was expected."
                         + (moves.contains { $0.doubled == true }
                            ? " ×2 marks a team's first matches, which count double." : ""))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    ForEach(moves) { LineView(line: PowerRating.ledgerRow($0)) }
                    if let totals = PowerRating.totals(team) { TotalsView(totals: totals) }
                }
            }
        }
    }

    private func load() async {
        if state.value == nil { state = .loading }
        do {
            state = .loaded(try await app.client.powerRatingTeam(id: route.id, ageGroup: route.ageGroup))
        } catch {
            if Task.isCancelled { return }
            app.handle(error)
            state = .failed(error.displayMessage)
        }
    }
}

/// The rating, its places and the record.
private struct PowerRatingHeader: View {
    let team: PowerRatingTeam

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let rating = team.rating {
                Text(PowerRating.number(rating)).font(.largeTitle.bold().monospacedDigit())
            }
            if let places = PowerRating.places(team) { Text(places).font(.subheadline.weight(.medium)) }
            if let needed = team.needed {
                Text("Needs \(needed) more \(needed == 1 ? "match" : "matches") to be ranked.").font(.subheadline)
            }
            if let mp = team.mp, let w = team.w, let d = team.d, let l = team.l {
                Text("P \(mp) · \(w)-\(d)-\(l)").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// One match: the result over its details, with the change and the rating after it.
private struct LineView: View {
    let line: PowerRating.Line

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if let result = line.result { Text(result).bold() }
                    Text(line.title.keepingScoresWhole).fixedSize(horizontal: false, vertical: true)
                }
                .font(.subheadline)
                if !line.detail.isEmpty {
                    Text(line.detail).font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let delta = line.delta {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(delta)
                        .font(.subheadline.monospacedDigit().weight(.semibold))
                        .foregroundStyle(Color.mtChange(line.direction))
                    if let after = line.after {
                        Text("→ \(after)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
                .fixedSize()
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Start + every change = the rating now.
private struct TotalsView: View {
    let totals: PowerRating.Totals

    var body: some View {
        VStack(spacing: 6) {
            LabeledContent("Start of season", value: totals.start)
            LabeledContent("\(totals.count) rated \(totals.count == 1 ? "match" : "matches")") {
                Text(totals.change).foregroundStyle(Color.mtChange(totals.direction))
            }
            Divider()
            LabeledContent { Text(totals.rating).foregroundStyle(.primary) } label: { Text("Power Rating now") }.bold()
        }
        .font(.subheadline.monospacedDigit())
    }
}

/// One point a week; with a single week there is no line to draw.
private struct PowerRatingHistory: View {
    let history: [PowerRatingTeam.Point]

    var body: some View {
        Group {
            if history.count == 1 {
                Text("\(Text(PowerRating.number(history[0].rating)).bold()) \(Text("· one week rated so far").foregroundStyle(.secondary))")
                    .font(.subheadline.monospacedDigit())
            } else {
                HStack(spacing: 8) {
                    Text(PowerRating.number(history[0].rating)).foregroundStyle(.secondary)
                    chart
                    Text(PowerRating.number(history[history.count - 1].rating)).bold()
                }
                .font(.caption.monospacedDigit())
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(PowerRating.historyLabel(history))
    }

    private var chart: some View {
        Chart(Array(history.enumerated()), id: \.offset) { week, point in
            LineMark(x: .value("Week", week), y: .value("Rating", point.rating))
                .foregroundStyle(Color.accentColor)
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartYScale(domain: .automatic(includesZero: false))
        .frame(height: 44)
    }
}

extension String {
    /// Stops a line breaking inside "4–3": word joiners round the en dash.
    var keepingScoresWhole: String { replacingOccurrences(of: "–", with: "\u{2060}–\u{2060}") }
}

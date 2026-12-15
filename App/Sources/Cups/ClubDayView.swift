import SwiftUI
import MTKit

/// One club's day at a tournament (web Club Day, SB-1953 / SB-1968).
struct ClubDayRoute: Hashable {
    let tournament: TournamentSummary
    let clubId: Int
    let clubName: String
    /// YYYY-MM-DD, the day it opens on.
    let day: String
}

/// Every match one club plays on one day, across all its ages and stages, in
/// kickoff order. One request per day; stage headers only when the day has more
/// than one stage. Kickoffs in venue time.
struct ClubDayView: View {
    let route: ClubDayRoute
    @Environment(AppModel.self) private var app

    @State private var day: String
    @State private var matches: [TournamentMatch] = []
    @State private var loadedDay: String?
    @State private var error: String?

    init(route: ClubDayRoute) {
        self.route = route
        _day = State(initialValue: route.day)
    }

    private var zone: TimeZone { FestSchedule.venueZone(route.tournament.location) ?? .current }

    private var days: [FilterDay] {
        ClubDay.days(start: route.tournament.startDate, end: route.tournament.endDate, including: route.day)
    }

    private var rows: [ClubDay.Row] {
        loadedDay == day ? ClubDay.rows(matches, clubId: route.clubId) : []
    }

    var body: some View {
        VStack(spacing: 0) {
            ClubDayHeader(day: day, days: days, record: ClubDay.record(rows).line,
                          zone: zone) { day = $0 }
            Divider()
            content.frame(maxHeight: .infinity)
        }
        .navigationTitle(route.clubName)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: day) { await load(force: false) }
    }

    @ViewBuilder private var content: some View {
        if let error {
            ContentUnavailableView {
                Label("Couldn't load", systemImage: "exclamationmark.triangle")
            } description: {
                Text(error)
            } actions: {
                Button("Try Again") { Task { await load(force: true) } }
            }
        } else if loadedDay != day {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if rows.isEmpty {
            ContentUnavailableView("No Matches", systemImage: "sportscourt",
                                   description: Text(ClubDay.emptyText(club: route.clubName, day: day)))
        } else {
            ClubDayList(sections: ClubDay.sections(rows), clubName: route.clubName, zone: zone)
                .refreshable { await load(force: true) }
        }
    }

    /// The club's matches on `day`. A refresh keeps the rows on screen until the
    /// answer lands; a new day shows a spinner, never the old day's rows.
    private func load(force: Bool) async {
        let key = day
        guard force || loadedDay != key else { return }
        error = nil
        do {
            let page = try await app.client.tournamentMatches(id: route.tournament.id, onDate: key,
                                                              limit: FestSchedule.pageSize, clubId: route.clubId)
            guard day == key else { return }
            matches = page.matches
            loadedDay = key
        } catch {
            guard day == key, !Task.isCancelled else { return }
            app.handle(error)
            if loadedDay != key { self.error = error.displayMessage }
        }
    }
}

/// Previous / next day around the day's name, the record and the time zone.
private struct ClubDayHeader: View {
    let day: String
    let days: [FilterDay]
    let record: String?
    let zone: TimeZone
    let onSelect: (String) -> Void

    var body: some View {
        HStack(spacing: 0) {
            arrow("chevron.left", "Previous day", FestSchedule.adjacentDay(days, day, step: -1))
            VStack(spacing: 2) {
                Text(FestSchedule.formatDayLong(day).isEmpty ? day : FestSchedule.formatDayLong(day))
                    .font(.headline)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            arrow("chevron.right", "Next day", FestSchedule.adjacentDay(days, day, step: 1))
        }
        .padding(.vertical, 6)
    }

    private var subtitle: String {
        let times = "Times \(FestSchedule.zoneAbbreviation(zone))"
        return [record.map { "Record \($0)" } ?? "All teams", times].joined(separator: "  ·  ")
    }

    private func arrow(_ icon: String, _ label: String, _ target: String?) -> some View {
        Button(label, systemImage: icon) { if let target { onSelect(target) } }
            .labelStyle(.iconOnly)
            .frame(width: 44, height: 44)
            .disabled(target == nil)
    }
}

private struct ClubDayList: View {
    let sections: [ClubDay.Section]
    let clubName: String
    let zone: TimeZone

    var body: some View {
        List {
            ForEach(sections) { section in
                Section {
                    ForEach(section.rows) { row in
                        NavigationLink(value: MatchRoute(id: row.id)) {
                            // Under a stage header the stage is said once, unless the
                            // row's league tells the club's teams apart.
                            ClubDayRowView(row: row, clubName: clubName, zone: zone,
                                           showStage: section.label == nil || row.league != nil)
                        }
                    }
                } header: {
                    if let label = section.label { Text(label) }
                }
            }
        }
        .listStyle(.plain)
    }
}

/// Age, the club's team against the opponent, stage, then kickoff or result.
private struct ClubDayRowView: View {
    let row: ClubDay.Row
    let clubName: String
    let zone: TimeZone
    let showStage: Bool

    private var kickoff: String? { FestSchedule.formatKickoff(row.match.scheduledKickoff, zone: zone) }
    private var team: String { row.team ?? clubName }
    private var matchup: String { "\(team) \(row.isHome ? "vs" : "at") \(row.opponent)" }
    private var stage: String? { showStage ? row.stageLine : nil }

    var body: some View {
        HStack(spacing: 10) {
            Text(row.ageGroup ?? "—")
                .font(.caption.bold())
                .frame(width: 44)
                .padding(.vertical, 4)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
            ClubBadge(name: row.opponent, size: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(matchup).font(.subheadline.weight(.semibold)).lineLimit(1)
                if let stage { Text(stage).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer(minLength: 4)
            Text(ClubDay.statusText(row, kickoff: kickoff))
                .font(.subheadline.monospacedDigit().weight(.semibold))
                .foregroundStyle(statusColor)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibility)
    }

    private var statusColor: Color {
        switch row.status {
        case .live: .red
        case .upcoming: .secondary
        case .final:
            switch row.result?.letter {
            case "W": .green
            case "L": .red
            default: .primary
            }
        }
    }

    private var accessibility: String {
        [row.ageGroup, matchup, stage, spokenStatus].compactMap { $0 }.joined(separator: ", ")
    }

    private var spokenStatus: String {
        switch row.status {
        case .upcoming: return kickoff.map { "Kick-off \($0)" } ?? "Kick-off to be decided"
        case .live: return row.result.map { "Live, \($0.score)" } ?? "Live"
        case .final:
            guard let result = row.result else { return "Full-time" }
            let verb = switch result.letter {
            case "W": "Won"
            case "L": "Lost"
            case "D": "Drew"
            default: "Full-time"
            }
            return [verb, result.score, result.pens].compactMap { $0 }.joined(separator: " ")
        }
    }
}

/// Team mode's way into Club Day: "All IFA teams on Thu Dec 10".
struct ClubDayLink: View {
    let tournament: TournamentSummary
    let team: TournamentTeam
    let day: String

    var body: some View {
        if let clubId = team.clubId {
            let club = team.clubName?.isEmpty == false ? team.clubName! : team.name
            NavigationLink(value: ClubDayRoute(tournament: tournament, clubId: clubId, clubName: club, day: day)) {
                Label("All \(club) teams on \(ClubDay.dayLabel(day))", systemImage: "calendar")
                    .font(.subheadline)
            }
        }
    }
}

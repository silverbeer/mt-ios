import SwiftUI
import MTKit

/// One tournament: each group's standings and matches, then knockout rounds
/// (Android TournamentDetailView). A match row opens the match. A large
/// tournament is read a day at a time instead (`FestView`).
struct TournamentView: View {
    let tournament: TournamentSummary
    @Environment(AppModel.self) private var app
    @State private var state: Loadable<TournamentLayout> = .idle

    var body: some View {
        VStack(spacing: 0) {
            AnnouncementStrip(tournament: tournament)
            content
        }
        .navigationTitle(tournament.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private var content: some View {
        Group {
            if tournament.isLarge {
                FestView(tournament: tournament)
            } else {
                LoadableView(state: state, retry: load) { layout in
                    if layout.sections.isEmpty {
                        ContentUnavailableView("No Matches", systemImage: "sportscourt",
                                               description: Text("No matches scheduled yet."))
                    } else {
                        sections(layout)
                    }
                }
                .refreshable { await load() }
                .task { await load() }
            }
        }
    }

    /// Kickoff times read in the venue's zone, as on the web (SB-1979).
    private var zone: TimeZone { FestSchedule.venueZone(tournament.location) ?? .current }

    private func sections(_ layout: TournamentLayout) -> some View {
        List {
            if let note = FestSchedule.zoneNote(venue: zone) {
                Text(note).font(.caption).foregroundStyle(.secondary).listRowSeparator(.hidden)
            }
            ForEach(layout.sections) { section in
                Section(section.title) {
                    if !section.standings.isEmpty { GroupStandings(rows: section.standings) }
                    ForEach(section.matches) { match in
                        NavigationLink(value: MatchRoute(id: match.id)) { TournamentMatchRow(match: match, zone: zone) }
                    }
                }
            }
        }
    }

    private func load() async {
        if state.value == nil { state = .loading }
        do {
            state = .loaded(TournamentLayout(try await app.client.tournament(id: tournament.id).matches))
        } catch is CancellationError {
        } catch {
            app.handle(error)
            state = .failed(error.displayMessage)
        }
    }
}

private enum Columns {
    static let stat: CGFloat = 24
    static let points: CGFloat = 32
}

/// Team · P W D L GD · PTS, for one group.
private struct GroupStandings: View {
    let rows: [TournamentStandings.Row]

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                Text("Team").frame(maxWidth: .infinity, alignment: .leading)
                ForEach(["P", "W", "D", "L", "GD"], id: \.self) { Text($0).frame(width: Columns.stat) }
                Text("PTS").frame(width: Columns.points)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            ForEach(rows) { row in
                HStack(spacing: 4) {
                    HStack(spacing: 8) {
                        ClubBadge(name: row.teamName, size: 20)
                        Text(row.teamName).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(Array([row.played, row.wins, row.draws, row.losses].enumerated()), id: \.offset) {
                        Text("\($0.element)").frame(width: Columns.stat).foregroundStyle(.secondary)
                    }
                    Text(row.goalDifference > 0 ? "+\(row.goalDifference)" : "\(row.goalDifference)")
                        .frame(width: Columns.stat)
                        .foregroundStyle(.secondary)
                    Text("\(row.points)").bold().frame(width: Columns.points)
                }
                .font(.subheadline.monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(row.teamName), \(row.points) points, played \(row.played), won \(row.wins), "
                    + "drawn \(row.draws), lost \(row.losses), goal difference \(row.goalDifference)")
            }
        }
        .padding(.vertical, 4)
    }
}

struct TournamentMatchRow: View {
    let match: TournamentMatch
    /// The venue's time zone; kickoff times read in it.
    var zone: TimeZone = .current

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                team(match.homeTeam)
                team(match.awayTeam)
                if !details.isEmpty {
                    Text(details).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if match.hasScore {
                VStack(alignment: .trailing, spacing: 6) {
                    Text(score(match.homeScore, match.homePenaltyScore))
                    Text(score(match.awayScore, match.awayPenaltyScore))
                }
                .font(.body.monospacedDigit().bold())
            }
            TournamentStatus(match: match, zone: zone).frame(width: 64, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }

    private func team(_ ref: TournamentTeamRef?) -> some View {
        let name = ref?.name.isEmpty == false ? ref!.name : "TBD"
        return HStack(spacing: 8) {
            ClubBadge(name: name, size: 20)
            Text(name).lineLimit(1)
        }
    }

    /// "2" or "2 (4)" with the shootout score.
    private func score(_ goals: Int?, _ pens: Int?) -> String {
        guard let goals else { return "" }
        return match.hasPenalties ? "\(goals) (\(pens ?? 0))" : "\(goals)"
    }

    private var details: String {
        [match.matchDate.map(dayTitle), match.ageGroup?.name, match.location]
            .compactMap { $0 }
            .joined(separator: " · ")
    }
}

private struct TournamentStatus: View {
    let match: TournamentMatch
    let zone: TimeZone

    var body: some View {
        switch match.status {
        case .live:
            Text("LIVE")
                .font(.caption2.bold())
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.mtDangerSolid, in: Capsule())
                .foregroundStyle(.white)
        case .completed:
            Text(match.hasPenalties ? "PENS" : "FT").font(.caption.bold()).foregroundStyle(.secondary)
        case .forfeit:
            Text("Forfeit").font(.caption).foregroundStyle(.secondary)
        case .postponed:
            Text("Postponed").font(.caption).foregroundStyle(Color.mtWarning)
        case .cancelled:
            Text("Cancelled").font(.caption).foregroundStyle(.secondary)
        case .scheduled, .tbd, .unknown:
            PhaseLabel(phase: { match.phase(now: $0, zone: zone) }, kickoff: kickoff)
        }
    }

    private var kickoff: String {
        FestSchedule.formatKickoff(match.scheduledKickoff, zone: zone) ?? "TBD"
    }
}

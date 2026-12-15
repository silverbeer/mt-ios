import SwiftUI
import MTKit

/// Tournament Match of the Day (SB-1975), the Android FestMotdBanner (SB-1950).
///
/// One strip per pick for the day, age group and stage being viewed, closed until
/// asked so a stack of one banner per stage costs a few rows rather than the first
/// screen. Opening it the first time loads the matchup for the stats panel; while it
/// loads, or if it fails, the panel is simply not there.
///
/// `live` is the list's own copy of the match when it is on the loaded page: fresher
/// scores than the pick's snapshot.
struct FestMotdBanner: View {
    let pick: TournamentMotd
    let live: TournamentMatch?
    /// All ages stacks every age's pick: then the strip says whose.
    let showAge: Bool
    @Environment(AppModel.self) private var app

    @State private var expanded = false
    @State private var matchup: Matchup?

    var body: some View {
        HStack(spacing: 0) {
            // The rail ties the strip to the marked row in the list below.
            Rectangle().fill(FestMotdMarker.accent).frame(width: 4)
            VStack(alignment: .leading, spacing: 0) {
                header
                if expanded {
                    FestMotdDetails(pick: pick, live: live, ageName: ageName, matchup: matchup)
                }
            }
        }
        .background(FestMotdMarker.accent.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .task(id: expanded) { await loadMatchup() }
    }

    private var header: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
        } label: {
            HStack(spacing: 8) {
                Text("◆ MOTD").font(.caption2.bold()).foregroundStyle(FestMotdMarker.accent)
                if showAge, let ageName { Text(ageName).font(.caption.weight(.semibold)) }
                if !stageLabel.isEmpty { Text(stageLabel).font(.caption.weight(.semibold)).lineLimit(1) }
                Text(FestMotd.teaser(state)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: expanded ? "chevron.up" : "chevron.down").font(.caption)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(headerAccessibility)
        .accessibilityValue(expanded ? "Expanded" : "Collapsed")
        .accessibilityHint(expanded ? "Closes the Match of the Day" : "Opens the Match of the Day")
    }

    private var state: FestMotd.State {
        FestMotd.state((live?.matchStatus ?? pick.match.matchStatus)?.rawValue)
    }

    private var stageLabel: String { pick.stageLabel ?? "" }

    private var ageName: String? {
        let name = (pick.ageGroup ?? pick.match.ageGroupName)?.trimmingCharacters(in: .whitespaces) ?? ""
        return name.isEmpty || name == "Unknown" ? nil : name
    }

    private var headerAccessibility: String {
        let age = showAge ? ageName : nil
        let label = stageLabel.isEmpty ? nil : stageLabel
        return (["Match of the Day", age, label, FestMotd.teaser(state)].compactMap { $0 }).joined(separator: ", ")
    }

    private func loadMatchup() async {
        guard expanded, matchup == nil else { return }
        do {
            let loaded = try await app.client.matchup(matchId: pick.match.id)
            guard !Task.isCancelled else { return }
            matchup = loaded
        } catch {
            // Decoration: no panel, never an error.
            if !Task.isCancelled { app.handle(error) }
        }
    }
}

/// The open strip: fixture (tap to open the match), blurb, stats panel, reasons.
private struct FestMotdDetails: View {
    let pick: TournamentMotd
    let live: TournamentMatch?
    let ageName: String?
    let matchup: Matchup?

    var body: some View {
        let tape = FestMotd.tape(matchup, stage: pick.stage)
        VStack(alignment: .leading, spacing: 6) {
            fixture
            if state == .live {
                Text("Live now").font(.caption2.bold()).foregroundStyle(.red)
            }
            if let blurb {
                Text(blurb).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            }
            if let tape { tapePanel(tape) }
            FestMotdReasons(reasons: FestMotd.bannerReasons(pick.reasons, ageGroup: ageName ?? "",
                                                            stageLabel: pick.stageLabel ?? "", tapeShown: tape != nil))
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
    }

    private var fixture: some View {
        NavigationLink(value: MatchRoute(id: pick.match.id)) {
            HStack(spacing: 8) {
                ClubBadge(name: homeName, size: 26)
                Text(homeName).font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(score).font(.headline.monospacedDigit())
                Text(awayName).font(.subheadline.weight(.semibold)).multilineTextAlignment(.trailing)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                ClubBadge(name: awayName, size: 26)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(homeName) \(score) \(awayName)")
        .accessibilityHint("Opens the match")
        .accessibilityAddTraits(.isButton)
    }

    private func tapePanel(_ tape: FestMotd.Tape) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let headline = FestMotd.tapeHeadline(tape) {
                Text(headline).font(.caption.bold()).foregroundStyle(FestMotdMarker.accent)
            }
            HStack(alignment: .top, spacing: 12) {
                FestMotdTapeColumn(name: homeName, side: tape.home, trailing: false)
                FestMotdTapeColumn(name: awayName, side: tape.away, trailing: true)
            }
        }
        .padding(.top, 4)
    }

    private var status: String? { (live?.matchStatus ?? pick.match.matchStatus)?.rawValue }
    private var state: FestMotd.State { FestMotd.state(status) }
    private var homeScore: Int? { live?.homeScore ?? pick.match.homeScore }
    private var awayScore: Int? { live?.awayScore ?? pick.match.awayScore }

    private var score: String {
        guard FestMotd.hasScore(status, homeScore, awayScore), let homeScore, let awayScore else { return "vs" }
        return "\(homeScore)–\(awayScore)"
    }

    private var homeName: String { name(live?.homeTeam?.name, pick.match.homeTeamName) }
    private var awayName: String { name(live?.awayTeam?.name, pick.match.awayTeamName) }

    private func name(_ fresh: String?, _ snapshot: String) -> String {
        if let fresh, !fresh.isEmpty { return fresh }
        return snapshot.isEmpty ? "TBD" : snapshot
    }

    private var blurb: String? {
        let text = FestMotd.tidyCopy(pick.blurb, stageLabel: pick.stageLabel ?? "")
        return text.isEmpty ? nil : text
    }
}

/// One team in the stats panel: table place, record and pts/match, last five.
private struct FestMotdTapeColumn: View {
    let name: String
    let side: FestMotd.TapeSide
    let trailing: Bool

    var body: some View {
        VStack(alignment: trailing ? .trailing : .leading, spacing: 2) {
            Text(name).font(.caption.weight(.semibold)).lineLimit(1)
            Text(FestMotd.rankLine(side) ?? "— not in a table")
                .font(.caption.weight(side.position != nil ? .bold : .regular))
                .foregroundStyle(side.position != nil ? HierarchicalShapeStyle.primary : .secondary)
            if let stats = FestMotd.statsLine(side) {
                Text(stats).font(.caption2).foregroundStyle(.secondary)
            }
            // Every strip reads oldest to newest; the API sends newest first.
            if !side.form.isEmpty { FestMotdFormStrip(results: side.form.reversed().map(\.result)) }
        }
        .multilineTextAlignment(trailing ? .trailing : .leading)
        .frame(maxWidth: .infinity, alignment: trailing ? .trailing : .leading)
    }
}

private struct FestMotdFormStrip: View {
    let results: [String]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(results.enumerated()), id: \.offset) { _, result in
                Text(result)
                    .font(.caption2.bold())
                    .foregroundStyle(.white)
                    .frame(width: 16, height: 16)
                    .background(color(result), in: RoundedRectangle(cornerRadius: 3))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Last \(results.count), oldest first: \(results.joined(separator: " "))")
    }

    private func color(_ result: String) -> Color {
        switch result {
        case "W": .green
        case "L": .red
        default: .gray
        }
    }
}

private struct FestMotdReasons: View {
    let reasons: [String]

    var body: some View {
        if !reasons.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text("WHY THIS MATCH").font(.caption2.bold()).foregroundStyle(FestMotdMarker.accent)
                    .padding(.top, 4)
                ForEach(Array(reasons.enumerated()), id: \.offset) { _, reason in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("▸").font(.caption).foregroundStyle(FestMotdMarker.accent).accessibilityHidden(true)
                        Text(reason).font(.caption).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

/// The "◆ Match of the Day" label on a picked row in the list.
struct FestMotdMarker: View {
    static let accent = Color.orange

    var body: some View {
        Text("◆ Match of the Day").font(.caption2.bold()).foregroundStyle(Self.accent)
    }
}

import SwiftUI
import MTKit

/// How the Power Rating works, the web's text (SB-1811, SB-2140, SB-2188). The worked examples
/// come from `PowerRatingModel`, so they can't drift from the formula stated beside them.
struct PowerRatingHowItWorks: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text("MT Power Rating: Homegrown teams U15 to U19 and pro academies U16 to U19, from results in MT.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    ForEach(HowText.beforeMaths) { HowSection(section: $0) }
                    HowMaths()
                    ForEach(HowText.afterMaths) { HowSection(section: $0) }
                }
                .padding()
            }
            .navigationTitle("How It Works")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

private struct HowSection: View {
    let section: HowText.Section

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(section.title).font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(Array(section.blocks.enumerated()), id: \.offset) { _, block in
                switch block {
                case .text(let text):
                    markdown(text)
                case .bullet(let text):
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("•").accessibilityHidden(true)
                        markdown(text)
                    }
                case .expectations:
                    HowExpectations()
                }
            }
        }
        .font(.subheadline)
    }

    private func markdown(_ text: String) -> some View {
        Text(LocalizedStringKey(text.keepingScoresWhole)).fixedSize(horizontal: false, vertical: true)
    }
}

/// What each rating gap says to expect.
private struct HowExpectations: View {
    private static let gaps = [0, 50, 100, 200, 300]

    var body: some View {
        VStack(spacing: 6) {
            row("Rating gap", "Stronger team expected to take").bold()
            ForEach(Self.gaps, id: \.self) { gap in
                Divider()
                row(gap == 0 ? "None" : "\(gap) points",
                    "\(PowerRating.percent(PowerRatingModel.expected(1500 + Double(gap), 1500))) of the points")
            }
        }
        .padding(.vertical, 4)
    }

    private func row(_ gap: String, _ share: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(gap).frame(width: 96, alignment: .leading)
            Text(share).frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct HowMaths: View {
    @State private var open = false

    var body: some View {
        DisclosureGroup("The maths", isExpanded: $open) {
            VStack(alignment: .leading, spacing: 10) {
                Text("E = 1 / (1 + 10^(−(R_team − R_opp + H)/400))\nnew R = R + K × G × (S − E)")
                    .font(.footnote.monospaced())
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
                ForEach(HowText.maths, id: \.symbol) { term in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(term.symbol).font(.subheadline.monospaced().bold())
                        Text(term.meaning)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.top, 8)
        }
        .font(.subheadline)
    }
}

/// The words, kept in step with the web's PowerRatingHowItWorks.vue.
private enum HowText {
    enum Block {
        case text(String), bullet(String), expectations
    }

    struct Section: Identifiable {
        let title: String
        let blocks: [Block]
        var id: String { title }

        init(_ title: String, _ blocks: [Block]) {
            self.title = title
            self.blocks = blocks
        }
    }

    private static func n(_ value: Double) -> String { PowerRating.number(Int(value)) }

    private static let start = n(PowerRatingModel.start)
    private static let k = n(PowerRatingModel.k)
    private static let kFirst = n(PowerRatingModel.kProvisional)
    private static let first = "\(PowerRatingModel.provisionalMatches)"
    private static let edge = n(PowerRatingModel.homeEdge)

    static let beforeMaths = [summary, match, examples, movement]
    static let afterMaths = [season, counts, proAcademies, national, reading, updates]

    private static let summary = Section("In short", [
        .text("Every Homegrown team from U15 to U19, and every pro academy squad from U16 to U19, has one number, its rating. Every Homegrown team starts at \(start). After each match, points pass from one team to the other. How many depends on how surprising the result was: beating a stronger team earns a lot, beating a weaker one earns a little, and a draw against a stronger team earns something too. Over a season, the rating settles where a team's results say it belongs."),
    ])

    private static let match = Section("What one match does", [
        .text("Before a match, the gap between the two ratings says what to expect. Equal teams are expected to share the points. The bigger the gap, the more the stronger team is expected to win:"),
        .expectations,
        .text("After the match, a team gains if it did better than expected and loses if it did worse. A win counts as a full point, a draw as half. The other team moves by the same amount the other way, so points pass between the two teams. The one exception: in a team's first \(first) rated matches its rating moves faster than its opponent's, as explained below."),
        .text("The home team gets a \(edge)-point head start in the expectation, because teams do better at home. Tournament matches, such as MLS NEXT Fest, have no home side."),
    ])

    private static let examples: Section = {
        let home = 1600.0, away = 1500.0, edge = PowerRatingModel.homeEdge
        func change(_ goalsFor: Int, _ goalsAgainst: Int) -> String {
            PowerRating.signed(PowerRatingModel.change(rating: home, opponent: away, home: edge,
                                                       goalsFor: goalsFor, goalsAgainst: goalsAgainst))
        }
        let expected = PowerRating.percent(PowerRatingModel.expected(home, away, home: edge))
        let upset = PowerRating.signed(PowerRatingModel.change(rating: 1500, opponent: 1700, goalsFor: 1, goalsAgainst: 0))
        let upsetExpected = PowerRating.percent(PowerRatingModel.expected(1500, 1700))
        return Section("Two examples", [
            .text("A \(n(home)) team plays a \(n(away)) team at home. It is expected to take \(expected) of the points."),
            .bullet("It wins 2–0: **\(change(2, 0))**. It was expected to win, so the gain is modest."),
            .bullet("It loses 0–1: **\(change(0, 1))**. Losing when you were expected to win costs more."),
            .text("At a tournament, a \(n(1500)) team beats a \(n(1700)) team 1–0. It was expected to take only \(upsetExpected) of the points, so the win is worth **\(upset)**. Upsets move ratings the most."),
        ])
    }()

    private static let movement = Section("How much it moves", [
        .bullet("Every match is worth \(k) points, and the move is that share of them the result was a surprise by. A result exactly as expected moves nothing; a complete surprise moves nearly all \(k)."),
        .bullet("For a team's first \(first) rated matches a match is worth \(kFirst). Every Homegrown team starts the season at \(start), and at \(k) a match a strong team would need most of the season to climb to its level; at \(kFirst) it gets there by mid-season. The price is that early matches are between teams the rating does not know yet, so they can move a lot."),
        .bullet("Winning by more counts for more: a 2-goal win moves 1.5 times as much as a 1-goal win, and a win by 3 or more 1.75 times. It works the same way for the losing side: losing by 2, or by 3 or more, costs 1.5 or 1.75 times as much."),
        .text("**Winning by more than 3 goals earns nothing extra. That is a deliberate choice: there is no reward for running up the score on youth players.**"),
    ])

    static let maths: [(symbol: String, meaning: String)] = [
        ("R", "a team's rating before the match"),
        ("H", "+\(edge) at home, −\(edge) away, 0 at tournaments"),
        ("E", "the share of the points the team was expected to take"),
        ("S", "the result: 1 for a win, ½ for a draw, 0 for a loss"),
        ("K", "\(k) in every competition; \(kFirst) for a team's first \(first) rated matches"),
        ("G", "1 for a draw or a 1-goal margin · 1.5 for 2 goals · 1.75 for 3 goals or more, for the winner and the loser alike"),
    ]

    private static let season: Section = {
        func next(_ rating: Double) -> String { n(PowerRatingModel.carriedOver(rating)) }
        let carry = PowerRating.percent(PowerRatingModel.rolloverCarry)
        return Section("Which season", [
            .bullet("The 2026-27 ratings start with the 2026 fall segment. No result from last season (2025-26) is used: every Homegrown team began this season at \(start), and pro academy squads higher (see Pro academies)."),
            .bullet("Spring 2027 results are added as they are played, so the ratings carry on through the whole season."),
            .bullet("Next season, 2027-28, starts from where 2026-27 ends. Players move up an age group, so a team's rating moves up with them: this season's U15 rating starts next season's U16, U16 starts U17, and U17 starts U19. Each keeps \(carry) of its distance from \(start), because squads change over the summer: a \(n(1800)) team starts next season at \(next(1800)), and a \(n(1400)) team at \(next(1400)). U15 is a new age group for every squad, so U15 teams start at \(start) and the U15 list appears once that season's MLS NEXT Fest is played."),
        ])
    }()

    private static let counts = Section("Which matches count", [
        .bullet("Homegrown League and Flex matches, including the Pro Player Pathway conferences, where pro academy squads play each other."),
        .bullet("These national events: **MLS NEXT Fest** (December 2026), and, once they are played, the **Generation adidas Cup**, the spring **MLS NEXT Flex** event and **MLS NEXT Cup**. Other tournaments are not rated."),
        .bullet("Only matches between two rated teams count."),
        .bullet("A match decided on penalties counts as a draw, at its regulation score, even where the table gives the winner 2 points."),
        .bullet("Forfeits are not rated: no football was played."),
        .bullet("Matches against teams outside the rated Homegrown and pro academy teams, such as Academy-division sides or visiting clubs at tournaments, are not rated."),
        .bullet("Pro academies (MLS club academies) are rated, so results against them count. They are explained below."),
    ])

    private static let proAcademies: Section = {
        let starts = PowerRatingModel.proStart.map { "**\(n(PowerRatingModel.start + $0.value))** at \($0.key)" }
        return Section("Pro academies", [
            .bullet("Pro academy squads (MLS club academies) play in the Pro Player Pathway League against other pro academies, and in a Flex conference one age group up against Homegrown teams: their U15 squad plays U16 Flex, U16 plays U17 and U18 plays U19."),
            .bullet("A match counts in the ratings of the age group it is played at, for both sides: a Homegrown U16 team that plays a pro U15 squad in U16 Flex has that match rated at U16. These Flex matches are the bridge between the two groups of teams."),
            .bullet("At MLS NEXT Fest their U15 squad plays U15. Its matches against other pro academies count in its U16 rating, since it is the same squad. A Fest match between a Homegrown U15 team and a pro academy is not rated: the Homegrown side is rated at U15, and the pro squad at U16."),
            .bullet("Even playing up, pro academy squads win most of their matches against Homegrown teams this season. Because they mostly play each other, starting them level would leave their ratings too low, and a Homegrown team that lost to one would be marked down as for an upset. So pro academy squads start higher: \(starts.dropLast().joined(separator: ", ")) and \(starts.last ?? ""). These starts are measured from this season's results, fixed for the season, and measured again next season."),
            .bullet("They are not in the Homegrown list. At U16, U17 and U19 they have a list of their own, on the same rating scale."),
        ])
    }()

    private static let national = Section("Comparing conferences", [
        .text("Most matches are played inside a conference, so two conferences can only be compared once their teams have played each other. MLS NEXT Fest is where that happens. A national list is shown only when at least 90% of the teams are connected by matches and every conference has at least 5 matches against other conferences. Until then, each conference is ranked on its own, because there is no evidence to compare them."),
    ])

    private static let reading = Section("Reading the list", [
        .bullet("**Tiers**, national list only: **Elite** 1,700+, **Contender** 1,600+ and **Above average** 1,500+."),
        .bullet("**Provisional**: fewer than \(first) rated matches, so the rating still moves quickly."),
        .bullet("**Low cross-conference data**: fewer than 3 matches against other conferences, so its place against teams from other conferences is less certain."),
        .bullet("**Not yet ranked**: a team needs 6 rated matches to get a place. Until then it is listed apart, with how many it has played."),
        .bullet("**Arrows** show places and points moved since the list a week earlier."),
        .bullet("**Strength of schedule**, in a team's details, is the average rating of the opponents it has played, each as it stood before that match. An opponent played twice counts twice."),
    ])

    private static let updates = Section("When it is updated", [
        .bullet("Every night, at \(updateTime). Each update uses every result in MT at that moment, so a weekend's matches appear the next morning."),
        .bullet("Each update replays the whole season from its first match, in date order. A corrected score or a late result is placed where it belongs, and every rating after it is worked out again."),
        .bullet("If no result has changed since the last update, nothing changes and no new list is made."),
        .bullet("**Updated**, at the top of the list, is the date of the update you are looking at."),
    ])

    /// "10:00 UTC (5:00 AM EST)": the nightly run, with the reader's own clock.
    private static var updateTime: String {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        guard let run = utc.date(bySettingHour: 10, minute: 0, second: 0, of: Date()) else { return "10:00 UTC" }
        let local = DateFormatter()
        local.locale = Locale(identifier: "en_US")
        local.setLocalizedDateFormatFromTemplate("jmmz")
        return "10:00 UTC (\(local.string(from: run)))"
    }
}

import SwiftUI
import MTKit

/// One draw per app run: every announcement on screen picks its line with it, so a
/// line stays put while the app is open and the next launch may show another.
enum AnnouncementDraw {
    static let seed = Double.random(in: 0..<1)

    static func line(_ tournament: TournamentSummary) -> String? {
        Announcements.pick(tournament.announcement, seed: seed)
    }
}

/// The tournament's announcement under its title (SB-1977). No announcement, no strip.
struct AnnouncementStrip: View {
    let tournament: TournamentSummary

    var body: some View {
        if let line = AnnouncementDraw.line(tournament) {
            Label(line, systemImage: "megaphone.fill")
                .font(.subheadline)
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal)
                .padding(.vertical, 8)
                .background(Color.accentColor.opacity(0.12))
                .accessibilityLabel("Announcement: \(line)")
        }
    }
}

/// The unseen-announcement count on the Cups tab: active tournaments whose
/// announcement this device has not seen. Opening Cups marks them seen.
@MainActor @Observable
final class AnnouncementBadge {
    private(set) var tournaments: [TournamentSummary] = []
    private var seen: [String]
    private let defaults: UserDefaults
    static let storageKey = "announcements.seen"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        seen = defaults.stringArray(forKey: Self.storageKey) ?? []
    }

    var unseen: Int { Announcements.unseenCount(tournaments, seen: seen) }

    /// Any failure is no badge: it is a nudge, never an error.
    func load(using client: APIClient) async {
        guard let list = try? await client.tournaments(seasonId: nil) else { return }
        tournaments = list
    }

    func markSeen() {
        let updated = Announcements.markSeen(seen, current: Announcements.currentKeys(tournaments))
        guard updated != seen else { return }
        seen = updated
        defaults.set(seen, forKey: Self.storageKey)
    }
}

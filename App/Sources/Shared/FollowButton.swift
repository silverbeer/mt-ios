import SwiftUI
import MTKit

/// Follow / Following for one team's squad (SB-1956, Android FollowButton). Shares
/// `FollowStore`, so a follow here shows on the team page and in Profile at once.
/// The first follow asks for notification permission (`FollowStore.onFirstFollow`).
struct FollowButton: View {
    let teamId: Int
    let teamName: String
    /// The squad to follow; nil follows every age group of the team.
    let ageGroupId: Int?
    @Environment(AppModel.self) private var app
    @Environment(FollowStore.self) private var follows
    @State private var busy = false
    @State private var error: String?

    private var following: Bool { follows.isFollowing(teamId, ageGroupId: ageGroupId) }

    var body: some View {
        Group {
            if !follows.isLoaded {
                // Until follows load, "Follow" could be wrong about a team already followed.
                ProgressView().controlSize(.small).frame(height: 30)
            } else if following {
                Button(action: toggle) {
                    // White set on the icon itself: in a List it would take the accent colour.
                    Label { Text("Following") } icon: { Image(systemName: "checkmark").foregroundStyle(.white) }
                }
                    .buttonStyle(.borderedProminent)
                    .tint(.mtBrand500)
            } else {
                Button(action: toggle) { Label("Follow", systemImage: "bell") }
                    .buttonStyle(.bordered)
            }
        }
        .controlSize(.small)
        .font(.subheadline.weight(.semibold))
        .disabled(busy)
        .sensoryFeedback(.selection, trigger: following)
        .accessibilityLabel(following ? "Following \(teamName)" : "Follow \(teamName)")
        .task { if !follows.isLoaded { try? await follows.load(using: app.client) } }
        .alert("Couldn't update follow", isPresented: Binding(
            get: { error != nil }, set: { if !$0 { error = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(error ?? "")
        }
    }

    private func toggle() {
        busy = true
        Task {
            defer { busy = false }
            do {
                try await follows.toggle(TeamRoute(id: teamId, name: teamName), ageGroupId: ageGroupId,
                                         using: app.client)
            } catch {
                app.handle(error)
                self.error = error.displayMessage
            }
        }
    }
}

/// One Follow button under each side of a match, for the squad that side fielded.
struct MatchFollowRow: View {
    let match: Match

    var body: some View {
        HStack {
            FollowButton(teamId: match.homeTeamId, teamName: match.homeTeamName,
                         ageGroupId: match.squadAgeGroupId(home: true))
                .frame(maxWidth: .infinity)
            FollowButton(teamId: match.awayTeamId, teamName: match.awayTeamName,
                         ageGroupId: match.squadAgeGroupId(home: false))
                .frame(maxWidth: .infinity)
        }
        // Two buttons in one List row: each has a bordered style, so each takes its own taps.
    }
}

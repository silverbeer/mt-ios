import SwiftUI
import MTKit

/// A match known only by id (a tournament row): pushed onto a tab's stack,
/// loaded, then shown as the usual match view.
struct MatchRoute: Hashable {
    let id: Int
}

struct MatchRouteView: View {
    let route: MatchRoute
    @Environment(AppModel.self) private var app
    @State private var state: Loadable<Match> = .idle

    var body: some View {
        LoadableView(state: state, retry: load) { MatchDetailView(match: $0) }
            .task { if state.value == nil { await load() } }
    }

    private func load() async {
        state = .loading
        do {
            state = .loaded(try await app.client.match(id: route.id))
        } catch is CancellationError {
        } catch {
            app.handle(error)
            state = .failed(error.displayMessage)
        }
    }
}

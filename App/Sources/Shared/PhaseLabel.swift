import SwiftUI
import MTKit

/// A scheduled/TBD match's label (SB-1976, web SB-1958): the kickoff time until
/// kickoff, then "In Progress", "Awaiting score" two hours on, "Final" once a
/// score is posted, "Not reported" after the day. Re-reads the clock each minute.
struct PhaseLabel: View {
    let phase: (Date) -> MatchPhase?
    /// What to show before kickoff: "3:00 PM" or "TBD".
    let kickoff: String

    var body: some View {
        TimelineView(.everyMinute) { context in
            let current = phase(context.date)
            Text(current?.label ?? kickoff)
                .font(current == .final ? .caption.bold() : .caption)
                .italic(current == .notReported)
                .foregroundStyle(current == .inProgress ? Color.mtWarning : Color.secondary)
        }
    }
}

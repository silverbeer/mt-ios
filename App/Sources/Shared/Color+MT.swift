import SwiftUI
import MTKit

/// How the app uses MT's palette. The palette itself is `MtColours.swift`, which is copied, not edited.
extension Color {
    /// Amber highlight text, such as Match of the Day. `mtAccent400` is too light to read on white.
    static let mtHighlight = Color(uiColor: UIColor {
        UIColor($0.userInterfaceStyle == .dark ? Color.mtAccent400 : Color.mtAccent700)
    })

    /// A won or lost match ("W", "L"), as text or a dot; nil for a draw.
    /// As a fill, put `mtCard` text on it: white can't be read on these in dark mode.
    static func mtResult(_ letter: String?) -> Color? {
        switch letter {
        case "W": .mtSuccess
        case "L": .mtDanger
        default: nil
        }
    }
    /// A rating that went up or down, as text.
    static func mtChange(_ direction: PowerRating.Direction) -> Color {
        switch direction {
        case .up: .mtSuccess
        case .down: .mtDanger
        case .flat, .new: .secondary
        }
    }
}

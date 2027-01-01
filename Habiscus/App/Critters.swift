import SwiftUI

/// Habiscus's own cast: one small garden creature per daily task. Asleep until the task is done.
struct Critter: View {
    var kind: TaskKind
    var awake: Bool
    @Environment(\.colorScheme) private var scheme

    static func name(_ k: TaskKind) -> String {
        switch k {
        case .water: "Dewey"
        case .main: "Oakley"
        case .outdoor: "Sunny"
        case .diet: "Perry"
        case .reading: "Rocky"
        case .photo: "Aubrey"
        }
    }

    /// Pictures come from tools/render_art.swift, with a day and a night version of each.
    var body: some View {
        Image("\(kind.rawValue)-\(awake ? "awake" : "asleep")").resizable().scaledToFit()
            .background {
                if kind == .photo && awake && scheme == .dark { // glows at night once its photo is taken
                    Circle().fill(RadialGradient(colors: [.yellow.opacity(0.30), .clear], center: .center, startRadius: 0, endRadius: 50))
                }
            }
            .accessibilityHidden(true)
    }
}

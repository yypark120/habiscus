import AVFoundation
import UIKit

/// One call per moment, pairing a sound with a haptic. Sounds follow the silent switch and
/// never interrupt music.
@MainActor
enum Feedback {
    enum Moment: String { case tap, drop, wake, rustle, bloom }
    static var sounds = true
    static var haptics = true
    private static var players: [Moment: AVAudioPlayer] = [:]

    static func play(_ m: Moment) {
        if sounds {
            if players.isEmpty { try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers) }
            if players[m] == nil, let url = Bundle.main.url(forResource: m.rawValue, withExtension: "wav") {
                players[m] = try? AVAudioPlayer(contentsOf: url)
                players[m]?.volume = m == .tap ? 0.35 : 0.6
            }
            players[m]?.currentTime = 0
            players[m]?.play()
        }
        guard haptics else { return }
        switch m {
        case .tap: UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.6)
        case .rustle: UISelectionFeedbackGenerator().selectionChanged()
        case .drop: pulses([(.soft, 0.9, 0), (.light, 0.5, 0.11)])
        case .wake: pulses([(.soft, 0.5, 0), (.soft, 0.8, 0.08), (.medium, 1, 0.19)])
        case .bloom: pulses([(.soft, 0.4, 0), (.soft, 0.55, 0.13), (.light, 0.7, 0.26), (.light, 0.85, 0.39), (.medium, 1, 0.52), (.heavy, 0.8, 0.78)])
        }
    }

    private static func pulses(_ p: [(UIImpactFeedbackGenerator.FeedbackStyle, CGFloat, Double)]) {
        for (style, strength, delay) in p {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                UIImpactFeedbackGenerator(style: style).impactOccurred(intensity: strength)
            }
        }
    }
}

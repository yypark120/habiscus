import AVFoundation
import UIKit

/// One call per moment, pairing a sound with a haptic. Sounds follow the silent switch and
/// never interrupt music.
@MainActor
enum Feedback {
    enum Moment: String, CaseIterable { case tap, drop, wake, rustle, bloom }
    static var sounds = true
    static var haptics = true
    /// The creatures' own sounds. Needs `sounds` too.
    static var voices = true
    static var volume: Float = 1
    private static var players: [Moment: AVAudioPlayer] = [:]
    private static var last = Date.distantPast

    /// Loads every sound ahead of time, so the first one isn't late.
    static func ready() {
        guard players.isEmpty else { return }
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
        Task.detached(priority: .utility) { try? AVAudioSession.sharedInstance().setActive(true) } // slow the first time, so off the main thread
        for m in Moment.allCases {
            guard let url = Bundle.main.url(forResource: m.rawValue, withExtension: "wav"), let p = try? AVAudioPlayer(contentsOf: url) else { continue }
            p.prepareToPlay()
            players[m] = p
        }
    }

    static func play(_ m: Moment) {
        // One touch can set off two moments, such as a button that also changes tab. The tap gives way.
        if m == .tap, Date().timeIntervalSince(last) < 0.15 { return }
        last = Date()
        if sounds {
            ready()
            players[m]?.volume = (m == .tap ? 0.35 : 0.6) * volume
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

    /// What a creature can say. Each has its own recording, such as `water-hello.wav`.
    enum Line: String, CaseIterable { case hello, ask, giggle, yelp, sleepy }
    private static var lines: [String: AVAudioPlayer] = [:]

    static func voice(_ kind: TaskKind, _ line: Line) {
        last = Date()
        if sounds && voices {
            let name = "\(kind.rawValue)-\(line.rawValue)"
            if lines[name] == nil, let url = Bundle.main.url(forResource: name, withExtension: "wav") {
                lines[name] = try? AVAudioPlayer(contentsOf: url)
            }
            lines[name]?.volume = (line == .sleepy ? 0.3 : 0.5) * volume
            lines[name]?.currentTime = 0
            lines[name]?.play()
        }
        guard haptics else { return }
        let feel = feel(kind), soft: CGFloat = line == .sleepy ? 0.5 : 1
        switch line {
        case .hello: pulses([(feel, 0.7 * soft, 0), (feel, 0.9, 0.15)])
        case .ask, .sleepy: pulses([(feel, 0.7 * soft, 0)])
        case .giggle: pulses([(feel, 0.6, 0), (feel, 0.7, 0.11), (feel, 0.8, 0.22)])
        case .yelp: pulses([(feel, 1, 0)])
        }
    }

    /// Back on the ground after being carried.
    static func land(_ kind: TaskKind) {
        play(.rustle)
        if haptics { pulses([(feel(kind), 1, 0.12)]) }
    }

    /// The rock is heavy, the flower is light.
    private static func feel(_ kind: TaskKind) -> UIImpactFeedbackGenerator.FeedbackStyle {
        switch kind {
        case .water, .diet: .soft
        case .main: .medium
        case .outdoor: .light
        case .reading: .heavy
        case .photo: .rigid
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

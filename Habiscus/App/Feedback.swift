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
        // The taps land with the sounds, so they use the same beats as tools/make_sounds.py.
        let feel = feel(kind), soft: CGFloat = line == .sleepy ? 0.45 : 0.85
        pulses((beats[kind]?[line] ?? [0]).map { (feel, soft, $0) })
    }
    private static let beats: [TaskKind: [Line: [Double]]] = [
        .water: [.hello: [0, 0.10, 0.19], .ask: [0, 0.2], .giggle: [0, 0.11, 0.22, 0.33], .yelp: [0, 0.27], .sleepy: [0, 0.45]],
        .main: [.hello: [0, 0.13], .ask: [0, 0.11, 0.30], .giggle: [0, 0.07, 0.14, 0.21, 0.28, 0.35], .yelp: [0, 0.045], .sleepy: [0, 0.5]],
        .outdoor: [.hello: [0.05, 0.2], .ask: [0.04, 0.3], .giggle: [0, 0.12, 0.24, 0.36, 0.48], .yelp: [0.1, 0.16, 0.22], .sleepy: [0.1, 0.55]],
        .diet: [.hello: [0.12], .ask: [0.06, 0.38], .giggle: [0.04, 0.17, 0.30, 0.43, 0.56], .yelp: [0.12], .sleepy: [0.4]],
        .reading: [.hello: [0.05, 0.12, 0.19, 0.26], .ask: [0.06, 0.13, 0.32, 0.4, 0.48], .giggle: [0.06, 0.24, 0.45], .yelp: [0.04, 0.1, 0.16], .sleepy: [0.15, 0.4, 0.65, 0.9]],
        .photo: [.hello: [0.05, 0.24], .ask: [0.3], .giggle: [0.03, 0.14, 0.24, 0.35, 0.46], .yelp: [0.1], .sleepy: [0.15, 0.7]],
    ]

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

import SwiftUI

/// Something a creature does without being touched. A new one starts each time the value changes.
struct Act: Equatable {
    enum Move: Equatable {
        /// Looks toward a neighbour or about: -1 is left, 1 is right.
        case look(Double)
        case blink
        /// Nods off for a second and catches itself.
        case nod
        /// Asleep: shifts about, or opens its eyes for a moment.
        case stir, peep
        /// The ground shook.
        case jolt
        /// Its task was just finished.
        case finish
    }
    var move: Move
    private var id = UUID()
    init(_ move: Move) { self.move = move }

    struct Pose { var x = 0.0, y = 0.0, lean = 0.0 }
    /// Where a creature goes, as (value, seconds) one after another. Distances are shares of its size. They move and tilt, and never stretch.
    struct Steps { var x: [(Double, Double)] = [], y: [(Double, Double)] = [], lean: [(Double, Double)] = [] }

    func steps(_ kind: TaskKind) -> Steps {
        switch move {
        case .look(let way): Steps(lean: [(way * 4, 0.3), (way * 4, 1.3), (0, 0.35)])
        case .blink: Steps()
        case .nod: Steps(lean: [(9, 1.0), (-3, 0.14), (0, 0.3)])
        case .stir: Steps(lean: [(6, 0.5), (-3, 0.6), (0, 0.5)])
        case .peep: Steps(lean: [(3, 0.3), (3, 0.7), (0, 0.4)])
        case .jolt: Steps(y: [(-0.11, 0.1), (0, 0.13), (-0.03, 0.08), (0, 0.1)], lean: [(4, 0.1), (-3, 0.15), (0, 0.2)])
        case .finish:
            switch kind {
            case .water: // sinks into the grass, leaps and lands in a splash
                Steps(y: [(0.08, 0.2), (-0.42, 0.24), (0, 0.18), (-0.06, 0.12), (0, 0.12)], lean: [(0, 0.2), (-8, 0.2), (6, 0.22), (0, 0.2)])
            case .reading: // heaves itself up, hangs there and drops like the rock it is
                Steps(y: [(0, 0.14), (-0.3, 0.3), (-0.31, 0.1), (0, 0.07), (-0.02, 0.06), (0, 0.06)], lean: [(0, 0.14), (-7, 0.3), (-7, 0.1), (0, 0.07), (2, 0.08), (0, 0.12)])
            case .main: // three squats down in the grass, then a jump
                Steps(y: [(0.09, 0.18), (0, 0.16), (0.09, 0.18), (0, 0.16), (0.09, 0.18), (-0.24, 0.2), (0, 0.18), (-0.03, 0.08), (0, 0.08)])
            case .outdoor: // a lap of its patch
                Steps(x: [(-0.2, 0.22), (0.24, 0.42), (0, 0.24)], y: (0..<8).flatMap { _ in [(-0.09, 0.055), (0, 0.055)] }, lean: [(-11, 0.1), (-11, 0.12), (12, 0.1), (12, 0.32), (-6, 0.1), (0, 0.24)])
            case .diet: // dances from foot to foot
                Steps(x: [(-0.08, 0.18), (0.08, 0.24), (-0.08, 0.24), (0, 0.2)], y: [(-0.08, 0.09), (0, 0.09), (-0.1, 0.12), (0, 0.12), (-0.1, 0.12), (0, 0.12), (-0.06, 0.1), (0, 0.1)], lean: [(-14, 0.18), (14, 0.24), (-14, 0.24), (0, 0.2)])
            case .photo: // tips its head for the camera, and winks out the flash
                Steps(x: [(0.05, 0.25), (0.05, 0.65), (0, 0.2)], y: [(0, 0.1), (-0.07, 0.12), (0, 0.12)], lean: [(0, 0.12), (15, 0.16), (15, 0.62), (0, 0.25)])
            }
        }
    }
    /// Seconds into the move when the water splashes, the rock lands or the camera flashes. `cheer` in tools/make_sounds.py keeps the same time.
    static func beat(_ kind: TaskKind) -> Double {
        switch kind {
        case .water: 0.62
        case .reading: 0.61
        case .main: 1.0
        case .outdoor: 0.2
        case .diet: 0.35
        case .photo: 0.4
        }
    }
    /// Seconds into the move when the eyes open or close, and for how long.
    func blink(_ kind: TaskKind) -> (after: Double, lasting: Double)? {
        switch move {
        case .blink: (0, 0.13)
        case .nod: (0.35, 0.68)
        case .peep: (0.05, 1.3)
        case .finish: kind == .photo ? (0.42, 0.22) : nil
        default: nil
        }
    }
    /// Where the eyes go and for how long.
    var glance: (way: Glance, after: Double, lasting: Double)? {
        switch move {
        case .look(let way): (way < 0 ? .left : .right, 0.08, 1.5)
        case .peep: (.right, 0.45, 0.6)
        case .jolt: (.up, 0, 0.5)
        default: nil
        }
    }
}
/// Which way the pupils point, when it isn't straight ahead.
enum Glance: String { case left, right, up }

extension View {
    /// Plays an act when it changes.
    func performs(_ act: Act?, as kind: TaskKind, size: Double) -> some View {
        let foot = UnitPoint(x: 0.5, y: Critter.feet), s = act?.steps(kind) ?? .init()
        return keyframeAnimator(initialValue: Act.Pose(), trigger: act) { v, p in
            v.rotationEffect(.degrees(p.lean), anchor: foot)
                .offset(x: p.x * size, y: p.y * size)
        } keyframes: { _ in
            KeyframeTrack(\.x) { for k in s.x { CubicKeyframe(k.0, duration: k.1) } }
            KeyframeTrack(\.y) { for k in s.y { CubicKeyframe(k.0, duration: k.1) } }
            KeyframeTrack(\.lean) { for k in s.lean { CubicKeyframe(k.0, duration: k.1) } }
        }
    }

    /// Every few seconds one of these creatures looks about, blinks, nods off, or turns to the one beside it.
    func idles(_ cast: [(kind: TaskKind, awake: Bool)], cues: Binding<[TaskKind: Act]>) -> some View { modifier(Idling(cast: cast, cues: cues)) }
}

private struct Idling: ViewModifier {
    /// From left to right.
    var cast: [(kind: TaskKind, awake: Bool)]
    @Binding var cues: [TaskKind: Act]
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        content.task(id: cast.map(\.awake) + [still]) {
            guard !still, !cast.isEmpty else { return }
            while true {
                try? await Task.sleep(for: .seconds(.random(in: 1.5...4)))
                if Task.isCancelled { return }
                let i = cast.indices.randomElement()!, one = cast[i]
                guard one.awake else { cues[one.kind] = Act(Bool.random() ? .peep : .stir); continue }
                let beside = [i - 1, i + 1].filter { cast.indices.contains($0) }.randomElement()
                switch Int.random(in: 0..<10) {
                case 0..<3: cues[one.kind] = Act(.blink)
                case 3..<5: cues[one.kind] = Act(.nod)
                case 5..<7: cues[one.kind] = Act(.look(Bool.random() ? 1 : -1))
                default:
                    guard let beside else { cues[one.kind] = Act(.look(-1)); continue }
                    let way = beside > i ? 1.0 : -1
                    cues[one.kind] = Act(.look(way))
                    try? await Task.sleep(for: .milliseconds(450))
                    if Task.isCancelled { return }
                    if cast[beside].awake { cues[cast[beside].kind] = Act(.look(-way)) } // and it looks back
                }
            }
        }
    }
}

/// What flies up when a task is finished: water, dust, sparks, petals, leaves or a camera flash.
struct Burst: View {
    var kind: TaskKind
    var size: Double
    var began: Date
    static let length = 1.5
    @Environment(\.daypart) private var daypart

    var body: some View {
        TimelineView(.animation) { ctx in
            Canvas { g, area in
                let t = ctx.date.timeIntervalSince(began) - Act.beat(kind)
                guard t > 0 else { return }
                let foot = CGPoint(x: area.width / 2, y: area.height * 0.72)
                func dot(_ c: Color, _ x: Double, _ y: Double, _ w: Double, _ h: Double, turn: Double = 0, fade: Double, soft: Double = 0) {
                    guard fade > 0 else { return }
                    var g = g; g.opacity = min(1, fade); g.translateBy(x: foot.x + x * size, y: foot.y + y * size); g.rotate(by: .radians(turn))
                    if soft > 0 { g.addFilter(.blur(radius: soft * size)) }
                    g.fill(Path(ellipseIn: .init(x: -w * size / 2, y: -h * size / 2, width: w * size, height: h * size)), with: .color(c))
                }
                for i in 0..<14 {
                    let a = Double(i), r = (a * 0.618).truncatingRemainder(dividingBy: 1), side = a / 13 * 2 - 1 // r is different for each, and the same every time
                    switch kind {
                    case .water:
                        let y = -(1.5 + r * 1.1) * t + 3.4 * t * t, w = 0.05 + 0.04 * r
                        if y < 0.05 { dot([Color(0x5DB4F5, 0x5DB4F5), Color(0xBFE6FF, 0xBFE6FF), .white][i % 3], side * (0.15 + 0.75 * t), y, w, w * 1.3, turn: side * 0.6, fade: 1.6 - t * 1.6) }
                    case .reading:
                        if i % 3 == 0 { let y = -(0.9 + r) * t + 3.6 * t * t; if y < 0.04 { dot(Color(0x5B5A58, 0x6E6C69), side * (0.2 + 0.8 * t), y, 0.05, 0.045, turn: t * 9, fade: 1.3 - t) } }
                        else { let w = 0.14 + 0.3 * sqrt(t); dot(daypart == .night ? Color(0x59604F, 0x59604F) : Color(0xCDBD9C, 0xCDBD9C), side * (0.2 + 0.42 * sqrt(t)), -0.05 * r - 0.16 * t * r, w * (0.7 + 0.6 * r), w * 0.62, fade: 0.5 - t * 0.55, soft: 0.045) }
                    case .main:
                        let way = (-0.95 + 0.9 * (side + 1) / 2 * 1.1) * .pi, far = 0.42 + 0.34 * sqrt(t)
                        dot([Color(0xFFD25E, 0xFFD25E), Color(0xFF9F45, 0xFF9F45)][i % 2], cos(way) * far, -0.4 + sin(way) * far, 0.1, 0.026, turn: way, fade: 1.2 - t * 2)
                    case .outdoor:
                        dot([Color(0xF39AB0, 0xF39AB0), Color(0xFCD3DC, 0xFCD3DC)][i % 2], side * (0.3 + 0.35 * t) + 0.07 * sin(t * 5 + a), -0.75 - 0.25 * r + 0.55 * t, 0.085, 0.05, turn: a + t * 3, fade: min(t * 8, 1.5 - t * 1.25))
                    case .diet:
                        let way = a * 0.9 + t * 7, far = 0.3 + 0.3 * t
                        dot([Color(0x8CCB4B, 0x8CCB4B), Color(0xCFEA7A, 0xCFEA7A)][i % 2], cos(way) * far, -0.1 - 0.5 * r - 0.35 * t + sin(way) * 0.07, 0.085, 0.04, turn: way, fade: min(t * 8, 1.4 - t * 1.4))
                    case .photo:
                        guard i < 5 else { break }
                        let w = (0.09 + 0.08 * r) * sin(min(1, max(0, t - 0.08 * a) / 0.5) * .pi)
                        for q in 0..<2 { dot(.white, side * 1.6 + 0.9, -0.95 + 0.5 * r, w * 1.5, w * 0.24, turn: Double(q) * .pi / 2, fade: 1) }
                    }
                }
                if kind == .water { // a ring spreading through the grass
                    let w = (0.3 + 1.1 * t) * size
                    var g = g; g.opacity = max(0, 0.7 - t * 1.3)
                    g.stroke(Path(ellipseIn: .init(x: foot.x - w / 2, y: foot.y - w * 0.14, width: w, height: w * 0.28)), with: .color(.white), lineWidth: 2)
                }
                if kind == .photo, t < 0.3 {
                    let r = size * 0.95, c = CGPoint(x: foot.x, y: foot.y - size * 0.4)
                    g.fill(Path(ellipseIn: .init(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: .radialGradient(.init(colors: [.white.opacity(0.95 * (1 - t / 0.3)), .white.opacity(0)]), center: c, startRadius: 0, endRadius: r))
                }
            }
        }
        .frame(width: size * 2.4, height: size * 2.2)
        .offset(y: size * (Critter.feet - 0.5) - size * 2.2 * 0.22)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Pulling Today down past its top: the creatures look up, then hide.
@Observable @MainActor final class Peek {
    private(set) var pull = 0.0
    private(set) var hiding = false
    func pulled(_ d: Double) {
        pull = d
        if d > 64, !hiding { hiding = true; Feedback.play(.rustle) } else if d < 24, hiding { hiding = false }
    }
}

/// Waits until no sheet or dialog is over the page.
@MainActor func clearView() async {
    func covered() -> Bool {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController?.presentedViewController }.isEmpty == false
    }
    while covered(), !Task.isCancelled { try? await Task.sleep(for: .milliseconds(120)) }
}

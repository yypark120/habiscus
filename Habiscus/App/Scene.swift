import SwiftUI

/// The hill in the light of the moment. Night is the dark version of the midday picture.
struct Hill: View {
    @Environment(\.daypart) private var daypart
    var body: some View {
        ZStack { Image("hill" + daypart.suffix).resizable().scaledToFill().id(daypart).transition(.opacity) }.accessibilityHidden(true)
    }
}
extension Daypart {
    /// Ending of the picture names for this light.
    var suffix: String { self == .morning || self == .evening ? "-" + rawValue : "" }
}

/// The hillside at the top of Today. Creatures sleep in the moss until their task is done.
struct HabiscusScene: View {
    var log: DayLog
    var peek: Peek
    @Environment(\.daypart) private var daypart
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var cues: [TaskKind: Act] = [:]

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height, cast = TaskKind.allCases.filter(log.goals.tasks.contains)
            ZStack {
                ZStack {
                    Hill().offset(y: -Zoom.spare).frame(width: w, height: h, alignment: .top)
                    // More sky above the picture, from its top edge, for when the page is pulled down.
                    Hill().frame(width: w, height: 1, alignment: .top).clipped().scaleEffect(y: 600, anchor: .bottom).position(x: w / 2, y: 0.5 - Zoom.spare)
                    if daypart == .night { Fireflies(still: still) }
                    ForEach(cast) { t in
                        let n = TaskKind.allCases.firstIndex(of: t)!, size = w * 0.215
                        CritterSpot(kind: t, awake: log.isDone(t), size: size, place: n, peek: peek, cue: cues[t]) { if t == .reading { shake(cast, from: t) } }
                            .position(x: w * (0.13 + Double(n) * 0.148), y: h * (n % 2 == 0 ? 0.80 : 0.875) - size * (Critter.feet - 0.5))
                    }
                }
                .modifier(Zoom(peek: peek))
                PageEdge().position(x: w / 2, y: h - PageEdge.height / 2)
            }
            .clipShape(OpenTop())
            .idles(cast.map { ($0, log.isDone($0)) }, cues: $cues)
        }
    }

    /// Everyone else feels the rock land, the nearest first.
    private func shake(_ cast: [TaskKind], from rock: TaskKind) {
        let here = cast.firstIndex(of: rock) ?? 0
        for (i, t) in cast.enumerated() where t != rock {
            Task { try? await Task.sleep(for: .seconds(Act.beat(rock) + 0.05 * Double(abs(i - here)))); cues[t] = Act(.jolt) }
        }
    }
}

/// Cuts off everything but what's above, which shows when the page is pulled down.
private struct OpenTop: Shape {
    func path(in r: CGRect) -> Path { Path(CGRect(x: r.minX, y: r.minY - 600, width: r.width, height: r.height + 600)) }
}
/// Pulling the page down brings the whole hillside closer: the grass, and the creatures with it, so their feet stay where they stand.
/// It slows down before the outer ones leave the screen.
private struct Zoom: ViewModifier {
    var peek: Peek
    static let spare = 40.0
    func body(content: Content) -> some View {
        content.scaleEffect(1 + 0.14 * (1 - exp(-peek.pull / 80)), anchor: .init(x: 0.5, y: 0.84))
    }
}

private struct CritterSpot: View {
    var kind: TaskKind
    var awake: Bool
    var size: Double
    var place: Int
    var peek: Peek
    var cue: Act?
    var onFinish: () -> Void
    @State private var duck = 0.0
    @State private var peeping = false
    @Environment(Store.self) private var store
    @State private var hops = 0

    var body: some View {
        PlayfulCritter(kind: kind, awake: awake, size: size, nudge: hops, onHill: true, sprout: place, cue: cue, performs: true, looksUp: awake && peek.pull > 20, duck: duck, peeping: peeping, onFinish: onFinish)
        .task(id: peek.hiding) { await hide(peek.hiding) }
        // A full day sets them all hopping, one after another.
        .onChange(of: store.blooms) { Task { await clearView(); try? await Task.sleep(for: .milliseconds(1900 + place * 110)); hops += 1 } }
        .accessibilityElement()
        .accessibilityLabel("\(kind.label), \(awake ? "done" : "not done yet")")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { Feedback.chat(kind, awake: awake); hops += 1 }
    }

    /// Those awake duck into the grass, and after a moment some of them look out. Those asleep open their eyes.
    private func hide(_ hiding: Bool) async {
        guard hiding || duck > 0 || peeping else { return }
        try? await Task.sleep(for: .milliseconds((place * 5 % 6) * 45))
        if Task.isCancelled { return }
        guard awake else { peeping = hiding; return }
        peeping = false
        withAnimation(hiding ? .spring(duration: 0.28, bounce: 0.1) : .spring(duration: 0.5, bounce: 0.5)) { duck = hiding ? 1 : 0 }
        guard hiding else { if place == giggler { Feedback.voice(kind, .giggle) }; return }
        try? await Task.sleep(for: .milliseconds(650 + place * 130))
        if !Task.isCancelled { withAnimation(.smooth(duration: 0.4)) { duck = 0.3 } }
    }
    /// One of those awake gives the game away, a different one each minute.
    private var giggler: Int? {
        let log = store.log(store.today), up = TaskKind.allCases.indices.filter { log.goals.tasks.contains(TaskKind.allCases[$0]) && log.isDone(TaskKind.allCases[$0]) }
        return up.isEmpty ? nil : up[Int(Date().timeIntervalSince1970 / 60) % up.count]
    }
}

private struct Fireflies: View {
    var still: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: still)) { ctx in
            Canvas { g, size in
                let t = ctx.date.timeIntervalSinceReferenceDate
                for i in 0..<12 {
                    let a = Double(i)
                    let x = size.width * (0.5 + 0.47 * sin(a * 2.4 + t * 0.07 * (1 + a.truncatingRemainder(dividingBy: 3) * 0.3)))
                    let y = size.height * (0.45 + 0.25 * sin(a * 1.7 + t * 0.11))
                    let glow = 0.25 + 0.55 * pow(max(0, sin(t * 0.8 + a * 1.9)), 2)
                    g.fill(Path(ellipseIn: .init(x: x - 5, y: y - 5, width: 10, height: 10)), with: .color(.yellow.opacity(glow * 0.25)))
                    g.fill(Path(ellipseIn: .init(x: x - 1.5, y: y - 1.5, width: 3, height: 3)), with: .color(.yellow.opacity(glow)))
                }
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Seeds drifting up when every task is done.
struct Celebration: View {
    var trigger: Int
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var began: Date?
    var body: some View {
        ZStack {
            if let began, !still {
                TimelineView(.animation) { ctx in
                    Canvas { g, size in
                        let t = ctx.date.timeIntervalSince(began)
                        for i in 0..<36 {
                            let a = Double(i), life = (t - a * 0.03) / 2.6
                            guard life > 0, life < 1 else { continue }
                            let x = size.width * (0.5 + 0.48 * sin(a * 12.99)) + 18 * sin(t * 2 + a)
                            let y = size.height * (0.55 - life * 0.6) + 60 * cos(a * 3.1)
                            let hue: [Color] = [.yellow, .white, Color(0xF7B7C5, 0xF7B7C5), Color(0xBFE38E, 0xBFE38E)]
                            g.opacity = sin(life * .pi)
                            g.fill(Path(ellipseIn: .init(x: x, y: y, width: 7, height: 7)), with: .color(hue[i % 4]))
                        }
                    }
                }
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
        .onChange(of: trigger) { Task { await clearView(); began = Date() } }
        .task(id: began) {
            guard began != nil else { return }
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { began = nil }
        }
    }
}

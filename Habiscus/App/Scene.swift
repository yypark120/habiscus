import SwiftUI

/// The hill in the light of the moment. Night is the dark version of the midday picture.
struct Hill: View {
    @Environment(\.daypart) private var daypart
    var body: some View {
        ZStack { Image("hill" + daypart.suffix).resizable().scaledToFill().id(daypart).transition(.opacity) }.accessibilityHidden(true)
    }
}
/// The hill with its sky: the sun by day, and the moon and stars at night. The sky goes on above the picture for when the page is pulled down.
struct Hillside: View {
    /// How much of the top of the picture is out of view.
    var cut: Double
    var lights = true
    static let above = 600.0
    @Environment(\.daypart) private var daypart
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, tall = w * 1524 / 1290
            ZStack(alignment: .top) {
                Hill().frame(width: w, height: 1, alignment: .top).clipped().scaleEffect(y: Self.above, anchor: .bottom).offset(y: -1)
                Hill().frame(width: w, height: tall)
                if lights { Lights(daypart: daypart, top: cut).frame(width: w, height: tall + Self.above).offset(y: -Self.above) }
            }
            .offset(y: -cut)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    /// The sun, moon and stars, cut off where the grass begins so they rise and set behind it.
    private struct Lights: View {
        var daypart: Daypart
        var top: Double
        @Environment(\.accessibilityReduceMotion) private var still
        var body: some View {
            GeometryReader { g in
                let w = g.size.width, night = daypart == .night
                ZStack {
                    if night { Stars(still: still).transition(.opacity) }
                    TimelineView(.periodic(from: .now, by: 60)) { c in
                        let o = orb(c.date), x = o.isMoon ? 0.50 + 0.46 * o.along : 0.07 + 0.86 * o.along
                        let low = Horizon.crest(x) * w * 1524 / 1290 + 6, high = top + 56
                        Group { if o.isMoon { Moon(lit: o.lit, waxing: o.waxing) } else { Sunlight(daypart: daypart) } }
                            .position(x: w * x, y: Hillside.above + low + (high - low) * pow(sin(.pi * min(max(o.along, 0), 1)), 0.75))
                    }
                    .id(night).transition(.opacity)
                }
                .mask { Horizon() }
            }
        }
        private func orb(_ date: Date) -> Orb {
            #if DEBUG
            if Demo.value("-hour") == nil, let p = Demo.value("-sun") { return .init(isMoon: daypart == .night, along: ["morning": 0.1, "midday": 0.5, "evening": 0.92][p] ?? 0.3, lit: 0.55) }
            if let d = Demo.clock { return .at(d, daypart: daypart) }
            #endif
            return .at(date, daypart: daypart)
        }
    }

    /// Everything above the grass. The heights are read off the hill picture, from left to right, as shares of its height.
    private struct Horizon: Shape {
        static let heights = [0.463, 0.462, 0.461, 0.459, 0.457, 0.454, 0.451, 0.446, 0.440, 0.434, 0.428, 0.423, 0.419, 0.417, 0.418, 0.416, 0.413, 0.412, 0.415, 0.417, 0.423, 0.430, 0.434, 0.432, 0.430]
        static func crest(_ x: Double) -> Double {
            let at = min(max(x, 0), 1) * Double(heights.count - 1), i = min(Int(at), heights.count - 2)
            return heights[i] + (heights[i + 1] - heights[i]) * (at - Double(i))
        }
        func path(in r: CGRect) -> Path {
            Path { p in
                p.move(to: .zero)
                for (i, y) in Self.heights.enumerated() { p.addLine(to: .init(x: r.width * Double(i) / Double(Self.heights.count - 1), y: Hillside.above + y * (r.height - Hillside.above))) }
                p.addLine(to: .init(x: r.width, y: 0)); p.closeSubpath()
            }
        }
    }
}

private struct Sunlight: View {
    var daypart: Daypart
    var body: some View {
        let (disc, glow): (UInt32, UInt32) = switch daypart { case .morning: (0xFFF3DC, 0xFFD9A8); case .evening: (0xFFE9BE, 0xFFAE5E); default: (0xFFFBEA, 0xFFE9A8) }
        ZStack {
            Circle().fill(RadialGradient(colors: [Color(glow, glow).opacity(0.75), Color(glow, glow).opacity(0.25), Color(glow, glow).opacity(0)], center: .center, startRadius: 10, endRadius: 52)).frame(width: 104, height: 104)
            Circle().fill(Color(disc, disc)).frame(width: 30, height: 30).blur(radius: 0.6)
        }
    }
}

private struct Moon: View {
    var lit: Double, waxing: Bool
    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [.white.opacity(0.22), .white.opacity(0)], center: .center, startRadius: 8, endRadius: 36)).frame(width: 72, height: 72)
            Circle().fill(.white.opacity(0.10)).frame(width: 26, height: 26)
            ZStack {
                Circle().fill(Color(0xF2EFDC, 0xF2EFDC))
                ForEach([(-4.0, -3.0, 6.0), (4.5, 2.5, 7.5), (-2.5, 6.0, 4.0), (4.0, -7.0, 3.5)], id: \.0) { c in Circle().fill(Color(0xCFCDBD, 0xCFCDBD)).frame(width: c.2).offset(x: c.0, y: c.1) }
            }
            .frame(width: 26, height: 26).clipShape(Phase(lit: max(lit, 0.1), waxing: waxing)) // a thin crescent at least, so there's always a moon
        }
    }
    private struct Phase: Shape {
        var lit: Double, waxing: Bool
        func path(in r: CGRect) -> Path {
            let side = waxing ? 1.0 : -1.0, edge = stride(from: -90.0, through: 90, by: 6).map { $0 * .pi / 180 }
            func at(_ a: Double, _ k: Double) -> CGPoint { .init(x: r.midX + side * k * cos(a) * r.width / 2, y: r.midY + sin(a) * r.height / 2) }
            return Path { p in p.addLines(edge.map { at($0, 1) } + edge.reversed().map { at($0, 1 - 2 * lit) }); p.closeSubpath() }
        }
    }
}

private struct Stars: View {
    var still: Bool
    /// Across from 0 to 1, height above the grass in points, size, and where each is in its twinkle. The same every night.
    private static let all: [(x: Double, up: Double, size: Double, beat: Double)] = {
        var seed: UInt64 = 75
        func next() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 33) / Double(UInt64(1) << 31) }
        return (0..<110).map { _ in (next(), 8 + next() * 420, 0.7 + pow(next(), 3) * 1.5, next() * 2 * .pi) }
    }()
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 8, paused: still)) { c in
            Canvas { g, size in
                let t = c.date.timeIntervalSinceReferenceDate, grass = Hillside.above + (size.height - Hillside.above) * 0.45
                for s in Self.all {
                    let glow = 0.5 + 0.4 * sin(t * (0.5 + s.beat * 0.12) + s.beat)
                    g.fill(Path(ellipseIn: .init(x: s.x * size.width - s.size, y: grass - s.up - s.size, width: 2 * s.size, height: 2 * s.size)), with: .color(.white.opacity(glow)))
                }
            }
        }
    }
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
                    Hillside(cut: 40)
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
struct OpenTop: Shape {
    func path(in r: CGRect) -> Path { Path(CGRect(x: r.minX, y: r.minY - 600, width: r.width, height: r.height + 600)) }
}
/// Pulling the page down brings the whole hillside closer: the grass, and the creatures with it, so their feet stay where they stand.
/// It slows down before the outer ones leave the screen.
struct Zoom: ViewModifier {
    var peek: Peek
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
    @Environment(Store.self) private var store
    @State private var hops = 0

    var body: some View {
        HidingCritter(kind: kind, awake: awake, size: size, place: place, peek: peek, giggles: place == giggler, nudge: hops, cue: cue, onFinish: onFinish)
        // A full day sets them all hopping, one after another.
        .onChange(of: store.blooms) { Task { await clearView(); try? await Task.sleep(for: .milliseconds(1900 + place * 110)); hops += 1 } }
        .accessibilityElement()
        .accessibilityLabel("\(kind.label), \(awake ? "done" : "not done yet")")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { Feedback.chat(kind, awake: awake); hops += 1 }
    }

    /// One of those awake gives the game away, a different one each minute.
    private var giggler: Int? {
        let log = store.log(store.today), up = TaskKind.allCases.indices.filter { log.goals.tasks.contains(TaskKind.allCases[$0]) && log.isDone(TaskKind.allCases[$0]) }
        return up.isEmpty ? nil : up[Int(Date().timeIntervalSince1970 / 60) % up.count]
    }
}

/// A creature on the hill at the top of a page. When the page is pulled down it looks up, then hides, and peeks out again.
struct HidingCritter: View {
    var kind: TaskKind
    var awake: Bool
    var size: Double
    var place: Int
    var peek: Peek
    /// Laughs when it comes back out.
    var giggles = false
    var nudge = 0
    var cue: Act?
    var onFinish: () -> Void = {}
    @State private var duck = 0.0
    @State private var peeping = false

    var body: some View {
        PlayfulCritter(kind: kind, awake: awake, size: size, nudge: nudge, onHill: true, sprout: place, cue: cue, performs: true, looksUp: awake && peek.pull > 20, duck: duck, peeping: peeping, onFinish: onFinish)
            .task(id: peek.hiding) { await hide(peek.hiding) }
    }

    /// Those awake duck into the grass, and after a moment some of them look out. Those asleep open their eyes.
    private func hide(_ hiding: Bool) async {
        guard hiding || duck > 0 || peeping else { return }
        try? await Task.sleep(for: .milliseconds((place * 5 % 6) * 45))
        if Task.isCancelled { return }
        guard awake else { peeping = hiding; return }
        peeping = false
        withAnimation(hiding ? .spring(duration: 0.28, bounce: 0.1) : .spring(duration: 0.5, bounce: 0.5)) { duck = hiding ? 1 : 0 }
        guard hiding else { if giggles { Feedback.voice(kind, .giggle) }; return }
        try? await Task.sleep(for: .milliseconds(650 + place * 130))
        if !Task.isCancelled { withAnimation(.smooth(duration: 0.4)) { duck = 0.3 } }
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

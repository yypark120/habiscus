import SwiftUI

extension TaskKind {
    /// Each creature's own colour, used for its bars and labels.
    var color: Color {
        switch self {
        case .water: Palette.water
        case .main: Palette.bark
        case .outdoor: Palette.petal
        case .diet: Palette.pear
        case .reading: Palette.stone
        case .photo: Palette.plum
        }
    }
}

/// Habiscus's own cast: one small garden creature per daily task. Asleep until the task is done.
struct Critter: View {
    var kind: TaskKind
    var awake: Bool
    /// Breathes, and hops when it wakes up. Off where many are shown at once.
    var lively = false
    /// Change it to make the creature hop.
    var nudge = 0
    /// Lit like the hill behind it.
    var onHill = false
    /// The patch of grass it stands in. The grass never moves with the creature.
    var grass = true
    /// A soft shadow under the feet, for standing on a hill without its own grass.
    var shaded = false
    /// Where it is being dragged to, and whether it is in hand.
    var pull = CGSize.zero
    var held = false
    /// Out of the ground. Turning it on with an animation makes the creature grow from its feet.
    var up = true
    /// What it is doing of its own accord, and how big it is drawn.
    var act: Act?
    var size = 100.0
    /// Hops when its task is finished. Off for a creature that does something of its own instead.
    var hopsAwake = true
    /// Watching the top of the page, and how far down in the grass it is hiding, from 0 to 1. Nil for one that never hides.
    var looksUp = false
    var duck: Double?
    /// Asleep with its eyes open.
    var peeping = false
    @State private var blinking = false
    @State private var glance: Glance?
    @Environment(\.daypart) private var daypart
    @Environment(\.accessibilityReduceMotion) private var still

    /// How far down the picture the feet are. The rest is grass.
    nonisolated static let feet = 0.82

    /// Only shown where you pick an app icon.
    static func name(_ k: TaskKind) -> String {
        switch k {
        case .water: "Dewey"
        case .main: "Oakley"
        case .outdoor: "Hibby"
        case .diet: "Perry"
        case .reading: "Rocky"
        case .photo: "Aubrey"
        }
    }

    private struct Pose { var y = 0.0, lean = 0.0 }
    /// How each one moves: the rock barely lifts, the acorn rocks, the aubergine jumps highest. Smaller when asleep.
    private var reaction: (hop: Double, lean: Double) {
        let m: (Double, Double) = switch kind {
        case .water: (11, 6)
        case .main: (7, 13)
        case .outdoor: (15, 16)
        case .diet: (13, 7)
        case .reading: (5, 4)
        case .photo: (20, 3)
        }
        let k = awake || peeping ? 1 : 0.4
        return (m.0 * k, m.1 * k)
    }

    /// One layer of the picture: "-grass", "" for the creature, or "-front" for the blades in front of its feet.
    private func layer(_ part: String, awake: Bool) -> some View {
        Image("\(kind.rawValue)-\(awake ? "awake" : "asleep")\(part)\(onHill ? daypart.suffix : "")").resizable().scaledToFit()
    }

    var body: some View {
        ZStack {
            if grass { layer("-grass", awake: awake).opacity(up ? 1 : 0).transition(.opacity) }
            if shaded {
                GeometryReader { g in
                    Ellipse().fill(.black.opacity(0.5)).frame(width: g.size.width * 0.46, height: g.size.width * 0.1).blur(radius: g.size.width * 0.03).position(x: g.size.width / 2, y: g.size.height * (Self.feet + 0.005))
                }
                .opacity(up && pull == .zero ? 1 : 0)
            }
            creature
                .scaleEffect(up || still ? 1 : 0.1, anchor: .init(x: 0.5, y: Self.feet)).opacity(up ? 1 : 0)
                .rotationEffect(.degrees(still ? 0 : pull.width * 0.14), anchor: .top)
                .offset(pull)
                .offset(y: (duck ?? 0) * size * 0.8)
                .mask { // the ground it hides behind
                    GeometryReader { g in
                        let far = 600.0, floor = duck == nil || pull != .zero ? far : g.size.height * 0.88
                        Rectangle().frame(width: g.size.width + 2 * far, height: far + floor).offset(x: -far, y: -far)
                    }
                }
                .zIndex(pull.height > 0 ? 2 : 0) // carried toward you, it passes in front of the grass
            if grass { layer("-front", awake: awake).opacity(up ? 1 : 0).allowsHitTesting(false).zIndex(1).transition(.opacity) }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private var creature: some View {
        if lively && !still {
            picture
                .phaseAnimator([false, true]) { v, full in
                    // Only the sway belongs to this animation. Without the first part, a creature that has just been laid out grows into place as slowly as it breathes.
                    v.animation(nil, value: full).rotationEffect(.degrees(full ? 1.1 : -1.1), anchor: .init(x: 0.5, y: Self.feet))
                } animation: { _ in .easeInOut(duration: awake ? 1.1 : 2.2) }
                .keyframeAnimator(initialValue: Pose(), trigger: [nudge, awake && hopsAwake ? 1 : 0]) { v, p in
                    v.rotationEffect(.degrees(p.lean), anchor: .init(x: 0.5, y: Self.feet)).offset(y: p.y)
                } keyframes: { _ in
                    let m = reaction
                    KeyframeTrack(\.y) {
                        LinearKeyframe(0, duration: 0.08)
                        SpringKeyframe(-m.hop, duration: 0.2)
                        SpringKeyframe(0, duration: 0.45, spring: .bouncy)
                    }
                    KeyframeTrack(\.lean) {
                        CubicKeyframe(-m.lean, duration: 0.14)
                        CubicKeyframe(m.lean, duration: 0.18)
                        CubicKeyframe(-m.lean * 0.5, duration: 0.16)
                        SpringKeyframe(0, duration: 0.35, spring: .bouncy)
                    }
                }
                .performs(act, as: kind, size: size)
                .task(id: act) {
                    blinking = false
                    guard let b = act?.blink(kind) else { return }
                    if b.after > 0 { try? await Task.sleep(for: .seconds(b.after)) }
                    guard !Task.isCancelled else { return }
                    blinking = true
                    try? await Task.sleep(for: .seconds(b.lasting))
                    if !Task.isCancelled { blinking = false }
                }
                .task(id: act) {
                    glance = nil
                    guard let g = act?.glance else { return }
                    if g.after > 0 { try? await Task.sleep(for: .seconds(g.after)) }
                    guard !Task.isCancelled else { return }
                    glance = g.way
                    try? await Task.sleep(for: .seconds(g.lasting))
                    if !Task.isCancelled { glance = nil }
                }
        } else { picture }
    }

    /// The pictures come from tools/render_art.swift, with one version for each time of day.
    @ViewBuilder private var picture: some View {
        let open = peeping || awake != blinking
        if lively { // both at once, so eyes open and close in an instant instead of fading with the breathing
            let way = looksUp ? .up : glance
            ZStack {
                layer("", awake: false).opacity(open ? 0 : 1); layer("", awake: true).opacity(open ? 1 : 0)
                if open, let way { Image("\(kind.rawValue)-look-\(way.rawValue)\(onHill ? daypart.suffix : "")").resizable().scaledToFit().transition(.identity) }
            }
            .animation(nil, value: open).animation(nil, value: way)
        } else { layer("", awake: open) }
    }
}

/// A creature you can play with. Tap it and it reacts and says something. Hold it to pick it up and drag it about.
struct PlayfulCritter: View {
    var kind: TaskKind
    var awake: Bool
    var size: Double
    var nudge = 0
    var onHill = false
    var grass = true
    /// Its turn to sprout when the screen first opens. Nil means it is already there.
    var sprout: Int?
    /// Something for it to do now.
    var cue: Act?
    /// Has its own way of waking up when its task is finished, saved until you can see it.
    var performs = false
    var looksUp = false
    var duck: Double?
    var peeping = false
    var onFinish: () -> Void = {}
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var hops = 0
    /// The act it is on, and until when it can't be interrupted.
    @State private var act: Act?
    @State private var busy = Date.distantPast
    /// Whether it has been seen waking up.
    @State private var shown: Bool?
    @State private var burst: Date?
    @State private var inView = true
    /// Finished tasks that have had their moment, so it isn't repeated on the next tab.
    private static var cheered: Set<TaskKind> = []
    @State private var up = false
    @State private var pull = CGSize.zero
    @State private var held = false
    @State private var dropped = Date.distantPast
    /// Asleep, but woken for a moment by being touched.
    @State private var stirred = false
    @State private var stirs = 0

    var body: some View {
        Critter(kind: kind, awake: performs ? shown ?? awake : awake, lively: true, nudge: hops + nudge, onHill: onHill, grass: grass, shaded: onHill && !grass, pull: pull, held: held, up: up || sprout == nil,
                act: act, size: size, hopsAwake: !performs, looksUp: looksUp && !held, duck: still ? duck.map { _ in 0 } : duck, peeping: peeping || stirred)
            .overlay { if let burst { Burst(kind: kind, size: size, began: burst) } }
            .onGeometryChange(for: Bool.self) { $0.frame(in: .global).midY > 70 } action: { inView = $0 }
            .onChange(of: cue) { if let cue, !held, Date() > busy { act = cue } }
            .task(id: awake) { await wake() }
            .task(id: stirs) { // dozes off again once it's left alone
                guard stirred, !held else { return }
                try? await Task.sleep(for: .seconds(2.2))
                if !Task.isCancelled { stirred = false }
            }
            .onAppear { if let sprout, !up { withAnimation(.spring(duration: 0.55, bounce: 0.4).delay(0.1 + Double(sprout) * 0.06)) { up = true } } }
            .frame(width: size, height: size)
            .contentShape(.rect.inset(by: size * 0.14))
            .onTapGesture {
                guard !held, Date().timeIntervalSince(dropped) > 0.3 else { return }
                poke()
            }
            .gesture(PickUp { move in
                if !held { Feedback.lifted(kind); stirred = !awake; stirs += 1 }
                withAnimation(still ? nil : .interactiveSpring) { held = true; pull = Self.stretch(move) }
            } onEnd: {
                dropped = Date()
                withAnimation(still ? nil : .spring(duration: 0.5, bounce: 0.5)) { held = false; pull = .zero }
                hops += 1; stirs += 1
                Feedback.land(kind)
            })
    }

    /// Waits until the creature can be seen, then plays its moment.
    private func wake() async {
        guard performs else { return }
        if !awake { Self.cheered.remove(kind) }
        guard let was = shown, was != awake else { shown = awake; return }
        guard awake else { withAnimation(.smooth) { shown = false }; return }
        repeat {
            await clearView()
            try? await Task.sleep(for: .milliseconds(inView ? 350 : 120))
            if Task.isCancelled { return }
        } while !inView
        withAnimation(.spring(duration: 0.55, bounce: 0.45)) { shown = true }
        guard Self.cheered.insert(kind).inserted else { hops += 1; return }
        Feedback.voice(kind, .cheer)
        guard !still else { return }
        busy = Date() + 1.6
        act = Act(.finish)
        onFinish()
        let now = Date()
        burst = now
        Task { try? await Task.sleep(for: .seconds(Burst.length + Act.beat(kind))); if burst == now { burst = nil } }
    }

    func poke() {
        let line = Feedback.chat(kind, awake: awake || stirred)
        if !awake, line != .sleepy, line != .murmur { stirred = true }
        hops += 1; stirs += 1
    }

    /// Follows the finger closely at first, then resists, so a creature never goes further than 80 points.
    private static func stretch(_ d: CGSize) -> CGSize {
        let far = hypot(d.width, d.height), k = far < 1 ? 1 : 80 * (1 - exp(-far / 80)) / far
        return CGSize(width: d.width * k, height: d.height * k)
    }
}

/// Press and hold, then drag. A quick swipe still scrolls the page.
private struct PickUp: UIGestureRecognizerRepresentable {
    var onMove: (CGSize) -> Void
    var onEnd: () -> Void
    final class Coordinator { var start = CGPoint.zero }
    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { .init() }
    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let g = UILongPressGestureRecognizer()
        g.minimumPressDuration = 0.2
        return g
    }
    func handleUIGestureRecognizerAction(_ g: UILongPressGestureRecognizer, context: Context) {
        let p = g.location(in: g.view?.window)
        switch g.state {
        case .began: context.coordinator.start = p; onMove(.zero)
        case .changed: onMove(.init(width: p.x - context.coordinator.start.x, height: p.y - context.coordinator.start.y))
        case .ended, .cancelled, .failed: onEnd()
        default: break
        }
    }
}

/// The hill behind a tab's title, with that tab's creatures standing beside it.
struct HillHeader<Extra: View>: View {
    struct Actor: Identifiable { var kind: TaskKind, awake: Bool, size = 104.0; var id: TaskKind { kind } }
    var title: String
    var cast: [Actor]
    /// How far the page is pulled down. The hill comes closer and the cast hides, as on Today.
    var peek: Peek
    /// Room the buttons take, so the cast stands clear of them.
    var clear = 138.0
    @ViewBuilder var extra: Extra
    @State private var cues: [TaskKind: Act] = [:]

    private let height = 168.0, ground = 142.0

    var body: some View {
        Color.clear.frame(height: height)
            .overlay { Hillside(cut: 96).modifier(Zoom(peek: peek)) }
            .overlay(alignment: .bottom) { PageEdge() }
            .clipShape(OpenTop())
            .overlay(alignment: .topTrailing) {
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(cast) { a in
                        let place = cast.firstIndex { $0.kind == a.kind } ?? 0
                        HidingCritter(kind: a.kind, awake: a.awake, size: a.size, place: place, peek: peek, giggles: place == 0, cue: cues[a.kind])
                            .alignmentGuide(.bottom) { $0.height * Critter.feet }
                            .padding(.horizontal, -a.size * 0.14)
                    }
                }
                .frame(height: ground, alignment: .bottom).padding(.trailing, Extra.self == EmptyView.self ? 22 : clear) // clear of the buttons
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).modifier(Zoom(peek: peek))
            }
            .overlay(alignment: .topLeading) {
                HStack {
                    Text(title).crayon(.largeTitle).dynamicTypeSize(...DynamicTypeSize.xLarge).foregroundStyle(Palette.sky).accessibilityAddTraits(.isHeader)
                    Spacer()
                    extra
                }
                .frame(height: 44).padding(.top, 66).padding(.horizontal, 20)
            }
            .animation(.snappy, value: cast.map(\.size))
            .idles(cast.map { ($0.kind, $0.awake) }, cues: $cues)
    }
}
extension HillHeader where Extra == EmptyView {
    init(title: String, cast: [Actor], peek: Peek) { self.init(title: title, cast: cast, peek: peek) { EmptyView() } }
}

/// The page's rounded top edge, laid over the foot of a hill.
struct PageEdge: View {
    static let height = 22.0
    var body: some View { UnevenRoundedRectangle(topLeadingRadius: 22, topTrailingRadius: 22).fill(Palette.page).frame(height: Self.height).allowsHitTesting(false).accessibilityHidden(true) }
}

extension View {
    /// For a page that scrolls under a hill: the grass stays sharp at the top edge, where iOS would blur it.
    /// Once the hill is out of the way, the page's own colour sits behind the clock instead.
    /// Tells `peek` how far the page is pulled down past its top.
    func sharpHill(_ height: Double, peek: Peek) -> some View {
        modifier(SharpHill(height: height))
            .onScrollGeometryChange(for: Double.self) { max(0, -$0.contentOffset.y - $0.contentInsets.top).rounded() } action: { _, d in peek.pulled(d) }
    }
}
private struct SharpHill: ViewModifier {
    var height: Double
    @State private var past = false
    func body(content: Content) -> some View {
        content.scrollEdgeEffectHidden(true, for: .top)
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y > height - 72 } action: { _, p in past = p }
            .overlay(alignment: .top) { Palette.page.frame(height: 0).background(Palette.page, ignoresSafeAreaEdges: .top).opacity(past ? 1 : 0).animation(.easeOut(duration: 0.15), value: past).allowsHitTesting(false) }
    }
}

/// An empty screen: a sleeping creature and what to do about it.
struct Nobody: View {
    var title: String
    var kind: TaskKind
    var text: String
    var body: some View {
        VStack(spacing: 4) {
            PlayfulCritter(kind: kind, awake: false, size: 110)
            Text(title).crayon(.title3).foregroundStyle(Palette.ink)
            Note(text).font(.subheadline).foregroundStyle(Palette.soft).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(.horizontal, 24).padding(.bottom, 12)
    }
}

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
    /// The creature tapped, and where it is on the screen.
    var onTap: (TaskKind, CGRect) -> Void
    @Environment(\.daypart) private var daypart
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                Hill().offset(y: -40).frame(width: w, height: h, alignment: .top).clipped()
                if daypart == .night { Fireflies(still: still) }
                ForEach(TaskKind.allCases.filter(log.goals.tasks.contains)) { t in
                    let n = TaskKind.allCases.firstIndex(of: t)!, size = w * 0.215
                    CritterSpot(kind: t, awake: log.isDone(t), size: size, place: n) { onTap(t, $0) }
                        .position(x: w * (0.13 + Double(n) * 0.148), y: h * (n % 2 == 0 ? 0.84 : 0.91) - size * (Critter.feet - 0.5))
                }
                LinearGradient(colors: [Palette.page.opacity(0), Palette.page], startPoint: .top, endPoint: .bottom)
                    .frame(height: 30).position(x: w / 2, y: h - 15).allowsHitTesting(false)
            }
            .clipped()
        }
    }
}

private struct CritterSpot: View {
    var kind: TaskKind
    var awake: Bool
    var size: Double
    var place: Int
    var onTap: (CGRect) -> Void
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var hops = 0
    @State private var frame = CGRect.zero

    var body: some View {
        PlayfulCritter(kind: kind, awake: awake, size: size, nudge: hops, onHill: true, sprout: place) { onTap(frame) }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
        .opacity(router.flight?.kind == kind ? 0 : 1)
        .animation(.spring(duration: 0.55, bounce: 0.45), value: awake)
        // A full day sets them all hopping, one after another.
        .onChange(of: store.blooms) { Task { try? await Task.sleep(for: .milliseconds(450 + place * 110)); hops += 1 } }
        .accessibilityElement()
        .accessibilityLabel("\(kind.label), \(awake ? "done" : "not done yet")")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { Feedback.voice(kind, awake ? .hello : .sleepy); onTap(frame) }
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
        .onChange(of: trigger) { began = Date() }
        .task(id: began) {
            guard began != nil else { return }
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { began = nil }
        }
    }
}

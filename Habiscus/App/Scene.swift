import SwiftUI

/// The hillside at the top of Today. Creatures sleep in the moss until their task is done.
struct HabiscusScene: View {
    var log: DayLog
    var onTap: (TaskKind) -> Void
    @Environment(Store.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var still

    /// Where each creature's feet are. The back row is smaller.
    private let spots: [TaskKind: CGPoint] = [
        .water: .init(x: 0.17, y: 0.635), .main: .init(x: 0.46, y: 0.60), .outdoor: .init(x: 0.77, y: 0.625),
        .diet: .init(x: 0.25, y: 0.865), .reading: .init(x: 0.55, y: 0.845), .photo: .init(x: 0.84, y: 0.865),
    ]

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                Image("hill").resizable().scaledToFill().frame(width: w, height: h).clipped().accessibilityHidden(true)
                if scheme == .dark { Fireflies(still: still) }
                ForEach(TaskKind.allCases.filter(log.goals.tasks.contains)) { t in
                    let p = spots[t]!, size = w * (p.y > 0.7 ? 0.345 : 0.27)
                    CritterSpot(kind: t, awake: log.isDone(t), size: size, custom: store.settings.companionImages[t.rawValue]) { onTap(t) }
                        .position(x: w * p.x, y: h * p.y - size * 0.33)
                }
                LinearGradient(colors: [Palette.page.opacity(0), Palette.page], startPoint: .top, endPoint: .bottom)
                    .frame(height: 50).position(x: w / 2, y: h - 25).allowsHitTesting(false)
            }
            .clipped()
        }
    }
}

private struct CritterSpot: View {
    var kind: TaskKind
    var awake: Bool
    var size: Double
    var custom: String?
    var onTap: () -> Void
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var hop = false

    var body: some View {
        Button {
            Feedback.play(.rustle)
            hop.toggle()
            onTap()
        } label: {
            ZStack {
                Group {
                    if let custom, let img = store.image(custom, maxPixels: 300) {
                        Image(uiImage: img).resizable().scaledToFit().saturation(awake ? 1 : 0.2).opacity(awake ? 1 : 0.75)
                    } else {
                        Critter(kind: kind, awake: awake)
                    }
                }
                .frame(width: size, height: size)
                .keyframeAnimator(initialValue: 0.0, trigger: [hop, awake]) { [still] v, y in
                    v.offset(y: still ? 0 : y)
                } keyframes: { _ in
                    SpringKeyframe(-20, duration: 0.2)
                    SpringKeyframe(0, duration: 0.45, spring: .bouncy)
                }
            }
            .contentShape(.rect.inset(by: size * 0.12))
        }
        .buttonStyle(.plain)
        .animation(.spring(duration: 0.55, bounce: 0.45), value: awake)
        .accessibilityLabel("\(kind.label), \(awake ? "done" : "not done yet")")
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

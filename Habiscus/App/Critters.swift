import SwiftUI

extension TaskKind {
    /// Each creature's own colour, used for its bars and labels.
    var color: Color {
        switch self {
        case .water: Palette.water
        case .main: Palette.bark
        case .outdoor: Palette.sun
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
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var still

    /// How far down the picture the feet are. The rest is grass.
    static let feet = 0.82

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

    var body: some View {
        if lively && !still {
            picture
                .phaseAnimator([false, true]) { v, full in
                    v.scaleEffect(x: full ? 0.99 : 1, y: full ? 1.025 : 1, anchor: .init(x: 0.5, y: Self.feet))
                } animation: { _ in .easeInOut(duration: awake ? 1.1 : 2.2) }
                .keyframeAnimator(initialValue: 0.0, trigger: [nudge, awake ? 1 : 0]) { v, y in v.offset(y: y) } keyframes: { _ in
                    SpringKeyframe(-16, duration: 0.2)
                    SpringKeyframe(0, duration: 0.45, spring: .bouncy)
                }
        } else { picture }
    }

    /// Your own picture if you chose one. The rest come from tools/render_art.swift, with a day and a night version of each.
    @ViewBuilder private var picture: some View {
        if let own = Store.shared.settings.companionImages[kind.rawValue], let img = Store.shared.image(own, maxPixels: 300) {
            Image(uiImage: img).resizable().scaledToFit().saturation(awake ? 1 : 0.2).opacity(awake ? 1 : 0.75).accessibilityHidden(true)
        } else {
            Image("\(kind.rawValue)-\(awake ? "awake" : "asleep")").resizable().scaledToFit()
                .background {
                    if kind == .photo && awake && scheme == .dark { // glows at night once its photo is taken
                        EllipticalGradient(colors: [.yellow.opacity(0.30), .clear])
                    }
                }
                .accessibilityHidden(true)
        }
    }
}

/// The hill behind a tab's title, with that tab's creatures standing on it.
struct HillHeader<Extra: View>: View {
    struct Actor: Identifiable { var kind: TaskKind, awake: Bool, size = 130.0; var id: TaskKind { kind } }
    var title: String
    var cast: [Actor]
    @ViewBuilder var extra: Extra

    private let height = 226.0, ground = 196.0

    var body: some View {
        Color.clear.frame(height: height)
            .overlay(alignment: .top) { Image("hill").resizable().scaledToFill().offset(y: -70).accessibilityHidden(true) }
            .overlay(alignment: .bottom) { LinearGradient(colors: [Palette.page.opacity(0), Palette.page], startPoint: .top, endPoint: .bottom).frame(height: 44) }
            .clipped()
            .overlay(alignment: .topTrailing) {
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(cast) { a in
                        Critter(kind: a.kind, awake: a.awake, lively: true).frame(width: a.size, height: a.size)
                            .alignmentGuide(.bottom) { $0.height * Critter.feet }
                            .padding(.horizontal, -a.size * 0.14)
                    }
                }
                .frame(height: ground, alignment: .bottom).padding(.trailing, Extra.self == EmptyView.self ? 22 : 104) // clear of the buttons
                .allowsHitTesting(false)
            }
            .overlay(alignment: .topLeading) {
                HStack {
                    Text(title).font(.largeTitle.bold()).foregroundStyle(Palette.sky).accessibilityAddTraits(.isHeader)
                    Spacer()
                    extra
                }
                .frame(height: 44).padding(.top, 62).padding(.horizontal, 22)
            }
            .animation(.snappy, value: cast.map(\.size))
    }
}
extension HillHeader where Extra == EmptyView {
    init(title: String, cast: [Actor]) { self.init(title: title, cast: cast) { EmptyView() } }
}

/// An empty screen: a sleeping creature and what to do about it.
struct Nobody: View {
    var title: String
    var kind: TaskKind
    var text: String
    var body: some View {
        VStack(spacing: 4) {
            Critter(kind: kind, awake: false, lively: true).frame(width: 150, height: 150)
            Text(title).font(.headline).foregroundStyle(Palette.ink)
            Text(text).font(.subheadline).foregroundStyle(Palette.soft).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(.horizontal, 24).padding(.bottom, 24)
    }
}

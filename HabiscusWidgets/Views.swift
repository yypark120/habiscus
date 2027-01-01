import SwiftUI
import WidgetKit

private extension WidgetData.Task {
    var color: Color {
        switch id {
        case "water": Palette.water
        case "main": Palette.bark
        case "outdoor": Palette.petal
        case "diet": Palette.pear
        case "reading": Palette.stone
        default: Palette.plum
        }
    }
    /// The same symbols as the buttons at the top of Today.
    var symbol: String {
        if let icon { return icon }
        return switch id {
        case "water": "drop.fill"
        case "main": "dumbbell.fill"
        case "outdoor": "figure.run"
        case "diet": "fork.knife"
        case "reading": "book.fill"
        default: "camera.fill"
        }
    }
}

/// The day count over the hill, with the creature whose turn it is. The wider one adds the checklist.
struct HomeView: View {
    var now: Moment
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetRenderingMode) private var mode

    private var light: Daypart {
        let sun = Daypart.at(now.date)
        return switch now.look { case "sun": sun; case "light": sun.fitting(dark: false); case "dark": .night; default: sun.fitting(dark: scheme == .dark) }
    }
    /// The average green of the grass along the widget's bottom edge.
    private var soil: Color {
        switch light { case .morning: Color(0x516424, 0x516424); case .evening: Color(0x51581E, 0x51581E); case .night: Color(0x1C391C, 0x1C391C); default: Color(0x55752A, 0x55752A) }
    }
    private var full: Bool { mode == .fullColor }

    var body: some View {
        HStack(spacing: 0) {
            scene
            if family == .systemMedium { list }
        }
        .environment(\.colorScheme, light == .night ? .dark : .light)
        .containerBackground(for: .widget) { ground.environment(\.colorScheme, light == .night ? .dark : .light) }
        .widgetURL(URL(string: "habiscus://today"))
    }

    private var scene: some View {
        ZStack(alignment: .topLeading) {
            // Clear and tinted Home Screens drop the background, so the hill is drawn as an outline there.
            if !full { HillLines().mask { LinearGradient(stops: [.init(color: .black, location: 0.8), .init(color: family == .systemMedium ? .clear : .black, location: 1)], startPoint: .leading, endPoint: .trailing) } }
            GeometryReader { g in
                let size = g.size.height * 0.62
                Creature(name: now.creature, light: light, since: now.date, size: size)
                    .position(x: g.size.width * 0.66, y: g.size.height * 0.94 - size * 0.32)
                    .id(now.creature).transition(.opacity).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(now.day.title).font(.custom(Crayon.name, fixedSize: 30)).lineLimit(2).minimumScaleFactor(0.6).padding(.top, 5)
                if now.day.needed > 0 { Text("\(now.day.done) of \(now.day.needed) done").font(.system(.footnote, design: .rounded).weight(.semibold)).contentTransition(.numericText()) }
            }
            .foregroundStyle(full ? Palette.sky : .primary).padding(.top, 12).padding(.leading, 16).padding(.trailing, 8)
            .accessibilityElement(children: .combine)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The checklist as round buttons, two across. Each opens its part of the app.
    private var list: some View {
        GeometryReader { g in
            let across = now.day.tasks.count > 3 ? 2 : 1, rows = max(1, (now.day.tasks.count + across - 1) / across)
            let size = min(46, (g.size.height - 20 - Double(rows - 1) * 6) / Double(rows))
            VStack(spacing: 0) {
                ForEach(0..<rows, id: \.self) { r in
                    HStack(spacing: 0) {
                        ForEach(now.day.tasks.dropFirst(r * across).prefix(across)) { t in
                            Link(destination: URL(string: "habiscus://\(t.id)")!) { badge(t, size).frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(.rect) }
                                .accessibilityLabel(t.label).accessibilityValue(t.done ? "Done" : "Not done")
                        }
                    }
                }
            }
            .padding(.vertical, 8).padding(.horizontal, 12)
        }
        .frame(maxWidth: 142, maxHeight: .infinity)
        .background { if full { Palette.page } }
    }
    private func badge(_ t: WidgetData.Task, _ size: Double) -> some View {
        Image(systemName: t.symbol).font(.system(size: size * 0.42, weight: .semibold)).foregroundStyle(full ? t.color : .primary)
            .frame(width: size, height: size)
            .background((full ? t.color : .primary).opacity(0.14), in: .circle)
            .overlay { if t.done { Circle().strokeBorder(full ? t.color : .primary, lineWidth: 2.5) } }
            .overlay(alignment: .bottomTrailing) { if t.done && !full { Circle().frame(width: size * 0.44, height: size * 0.44).offset(x: 4, y: 3).blendMode(.destinationOut) } }
            .compositingGroup()
            .overlay(alignment: .bottomTrailing) {
                if t.done {
                    // Tinted and clear Home Screens use one color, so there the check is cut out of the dot instead.
                    Group { if full { Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.card, Palette.moss) } else { Image(systemName: "checkmark.circle.fill") } }
                        .font(.system(size: size * 0.36)).offset(x: 3, y: 2)
                }
            }
            .widgetAccentable()
    }

    /// Fills the widget whatever its size. iOS has a dozen of them, and another set when Home Screen icons are set to Large.
    private var ground: some View {
        GeometryReader { g in
            // On the wide one the list covers the right side, so the hill only fills the rest.
            let w = family == .systemMedium ? g.size.width - 142 : g.size.width, tall = max(w * 1524 / 1290, g.size.height * 1.3)
            Image("hill" + light.suffix).resizable().frame(width: tall * 1290 / 1524, height: tall)
                .offset(x: (w - tall * 1290 / 1524) / 2, y: min(0, g.size.height * 0.66 - tall * 0.49))
                .frame(width: w, height: g.size.height, alignment: .topLeading).clipped()
                .overlay(alignment: .bottom) {
                    // When the app closes into the widget, iOS stretches the bottom row of pixels downward. Grass turns into stripes, so it ends in one flat green.
                    LinearGradient(stops: [.init(color: soil.opacity(0), location: 0), .init(color: soil, location: 0.65), .init(color: soil, location: 1)], startPoint: .top, endPoint: .bottom)
                        .frame(width: w, height: g.size.height * 0.16)
                }
        }
        .background(Palette.page)
    }
}

/// The hill in a few thin lines: its ridge, one fold in front, and some tufts of grass.
struct HillLines: View {
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                // The ridge follows the one in the picture.
                curve([(0, 0.66), (0.2, 0.645), (0.4, 0.6), (0.55, 0.57), (0.7, 0.56), (0.85, 0.58), (1, 0.6)], w, h).opacity(0.7)
                curve([(0, 0.87), (0.15, 0.83), (0.32, 0.82), (0.5, 0.86), (0.7, 0.93), (1, 0.96)], w, h).opacity(0.35)
                ForEach([(0.12, 0.77), (0.36, 0.74), (0.22, 0.94), (0.92, 0.77)], id: \.0) { x, y in
                    Path { p in
                        let c = CGPoint(x: w * x, y: h * y)
                        // Separate blades, each leaning its own way. Joined at the foot, they look like an arrow.
                        for (foot, lean, tall) in [(-3.5, -3.0, 6.0), (-0.5, -0.5, 10.0), (2.5, 3.5, 8.0)] {
                            p.move(to: .init(x: c.x + foot, y: c.y)); p.addQuadCurve(to: .init(x: c.x + foot + lean, y: c.y - tall), control: .init(x: c.x + foot, y: c.y - tall * 0.6))
                        }
                    }
                    .stroke(style: .init(lineWidth: 1.5, lineCap: .round)).opacity(0.5)
                }
            }
            .foregroundStyle(.primary)
        }
        .accessibilityHidden(true)
    }
    /// A smooth line through points given as shares of the width and height.
    private func curve(_ points: [(Double, Double)], _ w: Double, _ h: Double) -> some View {
        Path { p in
            let a = points.map { CGPoint(x: $0.0 * w, y: $0.1 * h) }
            p.move(to: a[0])
            for (one, two) in zip(a.dropFirst(), a.dropFirst(2)) { p.addQuadCurve(to: .init(x: (one.x + two.x) / 2, y: (one.y + two.y) / 2), control: one) }
            p.addLine(to: a[a.count - 1])
        }
        .stroke(style: .init(lineWidth: 2, lineCap: .round, lineJoin: .round))
    }
}

/// A creature that blinks and looks about. Widgets can't animate, but iOS keeps a timer's text ticking, so each pose sits
/// behind a timer whose font is solid for some digits and blank for the rest (tools/make_timer_fonts.py).
struct Creature: View {
    var name: String, light: Daypart, since: Date, size: Double
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        ZStack {
            pose("awake")
            if !still {
                // Looks one way for three seconds in every ten, and another way the next time.
                ForEach([("left", "Tick03"), ("right", "Tick14"), ("up", "Tick25")], id: \.0) { way, tens in
                    pose("look-" + way).mask { Tick(font: "Tick456", since: since, size: size) }.mask { Tick(font: tens, since: since, size: size, place: 1) }
                }
                // Two timers a little apart overlap for a fifth of a second, which makes a blink.
                pose("look-shut").mask { Tick(font: "Tick18", since: since, size: size) }.mask { Tick(font: "Tick07", since: since + 0.2, size: size) }
            }
        }
        .frame(width: size, height: size)
    }
    private func pose(_ p: String) -> some View {
        Image("\(name)-\(p)\(light.suffix)").resizable().widgetAccentedRenderingMode(.fullColor).scaledToFit().frame(width: size, height: size)
    }
}

/// One digit of a running timer, as a square. `place` 0 is the seconds, 1 the tens of seconds.
private struct Tick: View {
    var font: String, since: Date, size: Double, place = 0
    var body: some View {
        Text(since, style: .timer).font(.custom(font, fixedSize: size)).lineLimit(1).multilineTextAlignment(.trailing).environment(\.layoutDirection, .leftToRight)
            .frame(width: size * 9, height: size, alignment: .trailing).offset(x: size * Double(place))
            .frame(width: size, height: size, alignment: .trailing).clipped()
    }
}

struct DayView: View {
    var now: Moment
    @Environment(\.widgetFamily) private var family
    var body: some View {
        let d = now.day
        Group {
            switch family {
            case .accessoryInline: Text(d.needed > 0 ? "\(d.title), \(d.done) of \(d.needed) done" : d.title)
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    Text(d.title).font(.custom(Crayon.name, fixedSize: 21)).lineLimit(1).minimumScaleFactor(0.6).widgetAccentable()
                    if d.needed > 0 { Text("\(d.done) of \(d.needed) done").font(.system(.footnote, design: .rounded).weight(.medium)) }
                    Gauge(value: d.waterShare) { EmptyView() }.gaugeStyle(.accessoryLinearCapacity)
                    Label(d.water, systemImage: "drop.fill").font(.system(.caption2, design: .rounded)).labelIconToTitleSpacing(3).lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            default:
                Gauge(value: Double(d.number), in: 0...75) { Text("Day") } currentValueLabel: { Text("\(d.number)").font(.custom(Crayon.name, fixedSize: 20)) }
                    .gaugeStyle(.accessoryCircular).accessibilityLabel(d.title)
            }
        }
        .containerBackground(.clear, for: .widget).widgetURL(URL(string: "habiscus://today"))
    }
}

struct WaterView: View {
    var now: Moment
    var body: some View {
        Gauge(value: now.day.waterShare) { Image(systemName: "drop.fill") } currentValueLabel: { Image(systemName: now.day.waterShare >= 1 ? "checkmark" : "drop.fill") }
            .gaugeStyle(.accessoryCircularCapacity).accessibilityLabel("Water").accessibilityValue(now.day.water)
            .containerBackground(.clear, for: .widget).widgetURL(URL(string: "habiscus://water"))
    }
}

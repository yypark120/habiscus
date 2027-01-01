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

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(now.day.tasks) { t in
                Link(destination: URL(string: "habiscus://\(t.id)")!) {
                    HStack(spacing: 8) {
                        Image(systemName: t.done ? "checkmark.circle.fill" : "circle").font(.system(size: 15, weight: .medium)).foregroundStyle(t.done ? t.color : Palette.soft).widgetAccentable()
                        Text(t.label).font(.system(.subheadline, design: .rounded).weight(.medium)).foregroundStyle(full ? (t.done ? Palette.soft : Palette.ink) : .primary).lineLimit(1).minimumScaleFactor(0.7)
                        Spacer(minLength: 0)
                    }
                    .frame(maxHeight: .infinity)
                }
                .accessibilityLabel(t.label).accessibilityValue(t.done ? "Done" : "Not done")
            }
        }
        .padding(.vertical, 12).padding(.horizontal, 14).frame(maxWidth: 142, maxHeight: .infinity)
        .background { if full { Palette.page } }
    }

    /// Fills the widget whatever its size. iOS has a dozen of them, and another set when Home Screen icons are set to Large.
    private var ground: some View {
        GeometryReader { g in
            // On the wide one the list covers the right side, so the hill only fills the rest.
            let w = family == .systemMedium ? g.size.width - 142 : g.size.width, tall = max(w * 1524 / 1290, g.size.height * 1.3)
            Image("hill" + light.suffix).resizable().frame(width: tall * 1290 / 1524, height: tall)
                .offset(x: (w - tall * 1290 / 1524) / 2, y: min(0, g.size.height * 0.66 - tall * 0.49))
                .frame(width: w, height: g.size.height, alignment: .topLeading).clipped()
        }
        .background(Palette.page)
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

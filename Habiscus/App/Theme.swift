import SwiftUI

extension Color {
    init(_ light: UInt32, _ dark: UInt32) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}
extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

/// The hand lettering, for titles only. Body text stays in the system font.
enum Crayon {
    static let name = "GrandstanderRoman-Black"
    /// Navigation bars are drawn by UIKit, so they are told separately.
    @MainActor static func dressBars() {
        func font(_ size: CGFloat, _ style: UIFont.TextStyle, max: CGFloat) -> UIFont { UIFontMetrics(forTextStyle: style).scaledFont(for: UIFont(name: name, size: size) ?? .preferredFont(forTextStyle: style), maximumPointSize: max) }
        UINavigationBar.appearance().titleTextAttributes = [.font: font(21, .headline, max: 27)]
        let inset = NSMutableParagraphStyle() // lines the title up with the text in the cards, not their outer edge
        inset.firstLineHeadIndent = 20; inset.headIndent = 20; inset.lineBreakMode = .byTruncatingTail
        UINavigationBar.appearance().largeTitleTextAttributes = [.font: font(42, .largeTitle, max: 62), .paragraphStyle: inset]
    }
}
private struct Lettering: ViewModifier {
    @ScaledMetric private var drop: CGFloat
    let size: CGFloat, style: Font.TextStyle
    /// The font has almost no space above its capitals, so each title is moved down a little.
    init(_ style: Font.TextStyle) {
        self.style = style
        size = switch style { case .largeTitle: 45; case .title: 37; case .title2: 30; case .title3: 24; default: 21 }
        _drop = ScaledMetric(wrappedValue: style == .largeTitle ? size * 0.26 : size * 0.1, relativeTo: style)
    }
    func body(content: Content) -> some View {
        content.font(.custom(Crayon.name, size: size, relativeTo: style)).fontDesign(nil) // a font design would swap it for the system font
            .padding(.top, drop)
    }
}
extension View {
    func crayon(_ style: Font.TextStyle) -> some View { modifier(Lettering(style)) }
}

enum Palette {
    static let page = Color(0xEEF3E2, 0x111A15)
    static let card = Color(0xFBFCF5, 0x1C2821)
    static let ink = Color(0x24352A, 0xE9F0E2)
    static let soft = Color(0x526254, 0xA3B3A2)
    static let moss = Color(0x356A3B, 0x8CC98A)
    static let well = Color(0xE1EAD2, 0x2A392F)
    static let thumb = Color(0xFFFFFF, 0x4A5E50)
    static let water = Color(0x256885, 0x6DC0DE)
    static let clay = Color(0xA04F34, 0xE99A78)
    static let sun = Color(0x80580D, 0xF0C65C)
    static let plum = Color(0x83517D, 0xCD9CC6)
    static let bark = Color(0x95562C, 0xE2A470)
    static let petal = Color(0xB3264F, 0xFF93A8)
    /// Deleting and resetting. The system's red is too light to read on these backgrounds.
    static let red = Color(0xB3261E, 0xFF9A90)
    static let pear = Color(0x556F19, 0xC3DA62)
    static let stone = Color(0x5B6870, 0xAEBCC6)
    /// Text over the hill.
    static let sky = Color(0x1E3A33, 0xF1F5E8)
}

extension Mood {
    var color: Color {
        switch self {
        case .good: Palette.sun
        case .okay: Palette.moss
        case .bad: Palette.water
        }
    }
}

struct Card<Content: View>: View {
    var title: String
    /// Whose task this is. That creature sits on the corner and wakes up when the card is done.
    var kind: TaskKind?
    var done = false
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !title.isEmpty { HStack(spacing: 8) {
                Text(title).crayon(.title3)
                if done {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.moss)
                        .transition(.scale.combined(with: .opacity)).accessibilityLabel("Done")
                }
                Spacer(minLength: kind == nil ? 0 : 72)
            }
            .accessibilityElement(children: .combine) }
            content
        }
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, 16).padding(.vertical, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.card, in: .rect(cornerRadius: 26))
        .overlay(alignment: .topTrailing) {
            if let kind { PlayfulCritter(kind: kind, awake: done, size: 96).offset(x: -6, y: -36) }
        }
        .animation(.snappy, value: done)
    }
}

struct Meter: View {
    var value: Double
    var tint: Color
    /// A creature that walks along the bar as it fills.
    var walker: TaskKind?
    var walking = false
    private let size = 64.0
    var body: some View {
        GeometryReader { g in
            let x = g.size.width * min(max(value, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.well)
                Capsule().fill(tint).frame(width: max(value > 0 ? 12 : 0, x))
            }
            .overlay(alignment: .topLeading) {
                if let walker {
                    Critter(kind: walker, awake: walking || value >= 1, lively: true, grass: false).frame(width: size, height: size)
                        .offset(x: min(max(x, size * 0.3), g.size.width - size * 0.3) - size / 2, y: 3 - size * Critter.feet)
                }
            }
        }
        .frame(height: 10)
        .padding(.top, walker == nil ? 0 : size * 0.62)
        .animation(.spring(duration: 0.5, bounce: 0.2), value: value)
        .accessibilityHidden(true)
    }
}

extension Double {
    var lbs: String { formatted(.number.precision(.fractionLength(0...1))) }
}
extension String {
    /// For day keys: "Fri, Jan 1".
    var dayTitle: String { Day.date(self).formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) }
}

/// Green glass button with a label that stays readable in light and dark mode.
struct MainButton: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role, action: configuration.trigger) {
            configuration.label.foregroundStyle(Color(0xFFFFFF, 0x10231A))
        }
        .buttonStyle(.glassProminent).tint(Palette.moss)
    }
}

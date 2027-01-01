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

enum Palette {
    static let page = Color(0xEEF3E2, 0x111A15)
    static let card = Color(0xFBFCF5, 0x1C2821)
    static let ink = Color(0x24352A, 0xE9F0E2)
    static let soft = Color(0x5A6B5C, 0xA3B3A2)
    static let moss = Color(0x3F7A45, 0x8CC98A)
    static let well = Color(0xE1EAD2, 0x2A392F)
    static let water = Color(0x2F84A8, 0x6DC0DE)
    static let clay = Color(0xB4593A, 0xE99A78)
    static let sun = Color(0xB07A12, 0xF0C65C)
    static let plum = Color(0x83517D, 0xCD9CC6)
    static let bark = Color(0x95562C, 0xE2A470)
    static let pear = Color(0x6A8A1F, 0xC3DA62)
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
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Text(title).font(.title3.bold())
                if done {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.moss)
                        .transition(.scale.combined(with: .opacity)).accessibilityLabel("Done")
                }
                Spacer(minLength: kind == nil ? 0 : 72)
            }
            .accessibilityElement(children: .combine)
            content
        }
        .foregroundStyle(Palette.ink)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.card, in: .rect(cornerRadius: 26))
        .overlay(alignment: .topTrailing) {
            if let kind { Critter(kind: kind, awake: done, lively: true).frame(width: 96, height: 96).offset(x: -6, y: -36).allowsHitTesting(false) }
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
    private let size = 84.0
    var body: some View {
        GeometryReader { g in
            let x = g.size.width * min(max(value, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.well)
                Capsule().fill(tint).frame(width: max(value > 0 ? 12 : 0, x))
            }
            .overlay(alignment: .topLeading) {
                if let walker {
                    Critter(kind: walker, awake: walking || value >= 1, lively: true).frame(width: size, height: size)
                        .offset(x: min(max(x, size * 0.3), g.size.width - size * 0.3) - size / 2, y: 3 - size * Critter.feet)
                }
            }
        }
        .frame(height: 12)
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

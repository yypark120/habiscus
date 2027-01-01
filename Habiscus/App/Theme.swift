import SwiftUI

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

/// A flat button for the smaller actions on a card, with no outline or shadow.
struct QuietButton: ButtonStyle {
    var tint = Palette.moss
    var fill = Palette.well
    /// For a button that is only an icon.
    var round = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.subheadline.weight(.semibold)).lineLimit(1).foregroundStyle(tint)
            .padding(.horizontal, round ? 0 : 14).frame(minWidth: round ? 36 : nil, minHeight: 36)
            .background(fill, in: .capsule).padding(.vertical, 4).contentShape(.rect).padding(.vertical, -4)
            .opacity(configuration.isPressed ? 0.6 : enabled ? 1 : 0.4)
            .dynamicTypeSize(...(round ? .xxLarge : .accessibility5))
    }
}

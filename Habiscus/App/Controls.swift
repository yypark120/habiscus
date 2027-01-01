import SwiftUI

/// Changes the whole screen as one picture, so the page, the hill, the creatures and the glass all fade together.
@MainActor
enum Fader {
    static func fade(_ seconds: Double = 0.5, _ change: () -> Void) {
        var t = Transaction(); t.disablesAnimations = true
        let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        guard let window, let old = window.snapshotView(afterScreenUpdates: false) else { return withTransaction(t, change) }
        old.isUserInteractionEnabled = false
        window.addSubview(old)
        withTransaction(t, change)
        UIView.animate(withDuration: seconds, delay: 0.06, options: .curveEaseInOut) { old.alpha = 0 } completion: { _ in old.removeFromSuperview() }
    }
}

/// A few choices side by side. Flat, because the system's glass one mirrors its words along the edges as it slides.
struct Segments<Value: Hashable>: View {
    var title: String
    @Binding var selection: Value
    var choices: [(Value, String)]
    @Namespace private var space
    @Environment(\.accessibilityReduceMotion) private var still

    init(_ title: String, selection: Binding<Value>, _ choices: [(Value, String)]) { self.title = title; _selection = selection; self.choices = choices }

    private func place(_ v: Value) -> Int { choices.firstIndex { $0.0 == v } ?? 0 }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(choices, id: \.0) { value, label in
                let on = value == selection
                Button { if !on { Feedback.play(place(value) < place(selection) ? .back : .tap); withAnimation(still ? nil : .snappy(duration: 0.25)) { selection = value } } } label: {
                    Text(label).font(.subheadline.weight(on ? .semibold : .medium)).lineLimit(1).minimumScaleFactor(0.6)
                        .foregroundStyle(Palette.ink).frame(maxWidth: .infinity, minHeight: 36).padding(.horizontal, 4)
                        .background { if on { Capsule().fill(Palette.thumb).shadow(color: .black.opacity(0.12), radius: 2, y: 1).matchedGeometryEffect(id: "thumb", in: space) } }
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3).background(Palette.well, in: .capsule)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .contain).accessibilityLabel(title)
    }
}

/// The words beside a − / + control, with the number it changes picked out.
struct Dial: View {
    var before = "", number: String, after = ""
    init(_ before: String = "", _ number: String, _ after: String = "") { self.before = before; self.number = number; self.after = after }
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 6))) {
            if !before.isEmpty { Text(before) }
            Text(number).fontWeight(.bold).monospacedDigit().foregroundStyle(Palette.moss).contentTransition(.numericText())
                .padding(.horizontal, 8).padding(.vertical, 3).background(Palette.well, in: .rect(cornerRadius: 8))
            if !after.isEmpty { Text(after).lineLimit(2).minimumScaleFactor(0.85) }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel([before, number, after].filter { !$0.isEmpty }.joined(separator: " "))
    }
}

/// On and off choices laid out two across, for lists too long to read one per line.
struct ChipGrid<Item: Hashable>: View {
    var items: [Item]
    var label: (Item) -> String
    var isOn: (Item) -> Bool
    var locked: (Item) -> Bool = { _ in false }
    var toggle: (Item) -> Void
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        LazyVGrid(columns: Array(repeating: .init(.flexible(), spacing: 8), count: type.isAccessibilitySize ? 1 : 2), spacing: 8) {
            ForEach(items, id: \.self) { i in
                let on = isOn(i)
                Button { toggle(i) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? Palette.moss : Palette.soft)
                        Text(label(i)).font(.subheadline.weight(.medium)).foregroundStyle(Palette.ink).lineLimit(type.isAccessibilitySize ? 2 : 1).minimumScaleFactor(0.75)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12).frame(minHeight: 44)
                    .background(on ? Palette.moss.opacity(0.18) : Palette.well.opacity(0.6), in: .rect(cornerRadius: 14)).contentShape(.rect)
                }
                .buttonStyle(.plain).disabled(locked(i)).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

/// Says so when a page goes on past the bottom of the screen.
private struct MoreBelow: ViewModifier {
    @State private var more = false
    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { g in g.contentSize.height + g.contentInsets.bottom - g.contentOffset.y - g.containerSize.height > 30 } action: { _, m in withAnimation(.smooth(duration: 0.25)) { more = m } }
            .overlay(alignment: .bottom) {
                if more {
                    Label("Scroll for more", systemImage: "chevron.down").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.moss)
                        .padding(.horizontal, 14).padding(.vertical, 7).background(Palette.card, in: .capsule).shadow(color: .black.opacity(0.15), radius: 4, y: 1)
                        .frame(maxWidth: .infinity).padding(.top, 30).padding(.bottom, 4)
                        .background(LinearGradient(stops: [.init(color: Palette.page.opacity(0), location: 0), .init(color: Palette.page, location: 0.3)], startPoint: .top, endPoint: .bottom))
                        .allowsHitTesting(false).accessibilityHidden(true).transition(.opacity)
                }
            }
    }
}
extension View {
    func moreBelow() -> some View { modifier(MoreBelow()) }
    /// Shorter rows and gaps, so a form fits on one screen.
    func snug() -> some View { listSectionSpacing(12).environment(\.defaultMinListRowHeight, 44) }
}

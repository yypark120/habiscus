import SwiftUI

// The system draws form headings, notes, values and placeholders in greys that are too faint on the app's page colour.
// These stand in for SwiftUI's own types of the same name, so every form gets readable ones.

struct Section<Header: View, Content: View, Footer: View>: View {
    var content: Content, header: Header, footer: Footer
    init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header, @ViewBuilder footer: () -> Footer) {
        (self.content, self.header, self.footer) = (content(), header(), footer())
    }
    var body: some View {
        SwiftUI.Section { content } header: { header.foregroundStyle(Palette.ink) } footer: { footer.foregroundStyle(Palette.soft) }
    }
}

extension Section where Header == EmptyView {
    init(@ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) { self.init(content: content, header: { EmptyView() }, footer: footer) }
}
extension Section where Footer == EmptyView {
    init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header) { self.init(content: content, header: header, footer: { EmptyView() }) }
}
extension Section where Header == EmptyView, Footer == EmptyView {
    init(@ViewBuilder content: () -> Content) { self.init(content: content, header: { EmptyView() }, footer: { EmptyView() }) }
}
extension Section where Header == Text, Footer == EmptyView {
    init(_ title: String, @ViewBuilder content: () -> Content) { self.init(content: content, header: { Text(title) }, footer: { EmptyView() }) }
}

struct TextField: View {
    private var field: AnyView
    /// `placeholder` is darker where it stands for a value already in use, like a creature's own name.
    init(_ title: String, text: Binding<String>, axis: Axis = .horizontal, placeholder: Color = Palette.soft) {
        field = AnyView(SwiftUI.TextField(title, text: text, prompt: Text(title).foregroundStyle(placeholder), axis: axis))
    }
    init<F: ParseableFormatStyle>(_ title: String, value: Binding<F.FormatInput?>, format: F) where F.FormatOutput == String {
        field = AnyView(SwiftUI.TextField(title, value: value, format: format, prompt: Text(title).foregroundStyle(Palette.soft)))
    }
    init<F: ParseableFormatStyle>(_ title: String, value: Binding<F.FormatInput>, format: F) where F.FormatOutput == String {
        field = AnyView(SwiftUI.TextField(title, value: value, format: format, prompt: Text(title).foregroundStyle(Palette.soft)))
    }
    var body: some View { field }
}

private struct ReadableValue: LabeledContentStyle {
    func makeBody(configuration c: Configuration) -> some View {
        LabeledContent { c.content.foregroundStyle(Palette.soft) } label: { c.label }.labeledContentStyle(.automatic)
    }
}

extension View {
    /// A form on the app's own background.
    func formPage() -> some View {
        scrollContentBackground(.hidden).background(Palette.page).labeledContentStyle(ReadableValue()).pageSounds()
    }
}

/// Side by side, or stacked when the text is so large that words would break.
struct SideBySide<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var type
    var spacing: CGFloat = 10
    @ViewBuilder var content: Content
    var body: some View {
        (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing)) : AnyLayout(HStackLayout(spacing: spacing))) { content }
    }
}

private struct FittingTitle: ViewModifier {
    @Environment(\.dynamicTypeSize) private var type
    func body(content: Content) -> some View { content.navigationBarTitleDisplayMode(type.isAccessibilitySize ? .inline : .automatic) }
}
extension View {
    /// Large page titles are cut off at the largest text sizes, so long ones use the small style there.
    func fittingTitle() -> some View { modifier(FittingTitle()) }
}

extension EnvironmentValues {
    /// Setup's navigation bar drops the lettering on the pages it opens, so there they draw their own title.
    @Entry var lettersBars = false
}
private struct BarTitle: ViewModifier {
    @Environment(\.lettersBars) private var letters
    let title: String
    func body(content: Content) -> some View {
        content.navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar { if letters { ToolbarItem(placement: .principal) { Text(title).crayon(.headline).lineLimit(1).dynamicTypeSize(...DynamicTypeSize.xxLarge).accessibilityAddTraits(.isHeader) } } }
    }
}
extension View {
    func barTitle(_ title: String) -> some View { modifier(BarTitle(title: title)) }
}

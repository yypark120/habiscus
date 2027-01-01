import SwiftUI

/// Text that never leaves a word or two hanging on its last line. When it needs more than one line, they come out about the same length.
struct Note: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).evenLines() }
}

extension View {
    func evenLines() -> some View { EvenLines { self } }
}

/// Finds the narrowest width that takes no more lines than the full width does.
private struct EvenLines: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let text = subviews.first else { return .zero }
        guard let w = proposal.width, w.isFinite, w > 0 else { return text.sizeThatFits(proposal) }
        // Heights are always measured with room to spare. Given a limit, text cuts itself short instead of growing.
        func size(_ w: CGFloat) -> CGSize { text.sizeThatFits(.init(width: w, height: nil)) }
        let full = size(w)
        guard full.height > text.sizeThatFits(.unspecified).height + 1 else { return full }
        var low = w / 2, high = full.width
        while high - low > 2 {
            let mid = (low + high) / 2
            if size(mid).height > full.height + 1 { low = mid } else { high = mid }
        }
        return CGSize(width: ceil(high), height: full.height)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: .init(width: bounds.width, height: nil))
    }
}

import SwiftUI
#if canImport(FoundationModels)
import FoundationModels
#endif

/// USDA's food list, read once.
enum Foods {
    static let table = FoodTable(text: (try? String(contentsOf: Bundle.main.url(forResource: "foods", withExtension: "tsv")!, encoding: .utf8)) ?? "")
}

/// The on-device photo guess, with plain words for when it can't run.
@MainActor
enum Guesser {
    /// Why guessing isn't possible on this phone right now, or nil if it is.
    static var blocked: String? {
        guard #available(iOS 27.0, *) else { return "Guessing from a photo needs iOS 27 or later. You can still pick foods from the list." }
        if PhotoGuess.ready { return nil }
        return switch SystemLanguageModel.default.availability {
        case .unavailable(.appleIntelligenceNotEnabled): "Guessing from a photo needs Apple Intelligence. Turn it on in Settings, or pick foods from the list."
        case .unavailable(.modelNotReady): "Apple Intelligence is still downloading. Try again later, or pick foods from the list."
        default: "This device can't guess from photos. Pick foods from the list instead."
        }
    }

    /// False on a phone that can't run the model, whatever its settings.
    static var possible: Bool {
        guard #available(iOS 27.0, *) else { return false }
        #if targetEnvironment(simulator)
        return true
        #else
        return SystemLanguageModel.default.availability != .unavailable(.deviceNotEligible)
        #endif
    }

    static func guess(_ image: UIImage, hint: String) async throws -> [Portion] {
        guard #available(iOS 27.0, *), let cg = small(image) else { return [] }
        return try await PhotoGuess.guess(cg, hint: hint, table: Foods.table)
    }

    /// Looks up what someone typed, going by the photo for how much. Works without a photo, on phones that can't guess, and with guessing off.
    static func read(_ text: String, image: UIImage?, guessing: Bool) async -> (parts: [Portion], missed: [String]) {
        let typed = await Task.detached { TypedFood.read(text, in: Foods.table) }.value
        var hits: [(TypedFood, USDAFood)] = [], missed: [String] = []
        for t in typed.prefix(12) {
            if let f = Foods.table.search(t.name, limit: 1).first { hits.append((t, f)) } else { missed.append(t.name) }
        }
        var seen: [Int: Double] = [:]
        if #available(iOS 27.0, *), guessing, let image, PhotoGuess.ready, hits.contains(where: { $0.0.grams == nil }), let cg = small(image) {
            seen = (try? await PhotoGuess.weigh(hits.map { ($0.0.name, $0.1.usual) }, in: cg)) ?? [:]
        }
        return (hits.enumerated().map { Portion($0.element.0, $0.element.1, seen: seen[$0.offset]) }, missed)
    }

    /// Upright and no bigger than the model needs.
    private static func small(_ image: UIImage) -> CGImage? {
        let k = min(1, 1024 / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * k, height: image.size.height * k)
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1; fmt.opaque = true
        return UIGraphicsImageRenderer(size: size, format: fmt).image { _ in image.draw(in: .init(origin: .zero, size: size)) }.cgImage
    }
}

/// One food with an editable weight. Tap the name to change which food it is.
struct PortionRow: View {
    @Binding var portion: Portion
    @Environment(Store.self) private var store
    var change: () -> Void

    var body: some View {
        let f = portion.facts
        VStack(alignment: .leading, spacing: 8) {
            Button(action: change) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(portion.said ?? portion.name).fontWeight(.medium)
                    if portion.said != nil { Text(portion.name).font(.footnote).foregroundStyle(Palette.soft).lineLimit(1) }
                    Text(store.settings.food.text(f)).font(.footnote).foregroundStyle(Palette.soft)
                }
                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityHint("Choose a different food")
            HStack(spacing: 8) {
                step("minus", "Less", -1)
                TextField("Grams", value: $portion.grams, format: .number.precision(.fractionLength(0))).keyboardType(.numberPad)
                    .multilineTextAlignment(.center).frame(width: 60).padding(.vertical, 6).background(Palette.well, in: .capsule).accessibilityLabel("Grams of \(portion.said ?? portion.name)")
                Text("g").foregroundStyle(Palette.soft)
                step("plus", "More", 1)
                Spacer()
                Text("\((portion.grams / 28.35).formatted(.number.precision(.fractionLength(0...1)))) oz").font(.footnote).foregroundStyle(Palette.soft)
            }
        }
        .foregroundStyle(Palette.ink)
    }

    private func step(_ icon: String, _ label: String, _ way: Double) -> some View {
        Button("\(label) \(portion.said ?? portion.name)", systemImage: icon) {
            Feedback.play(.rustle)
            let by = portion.grams >= 200 ? 25.0 : portion.grams >= 60 ? 10 : 5
            portion.grams = max(5, portion.grams + way * by)
        }
        .labelStyle(.iconOnly).font(.subheadline.bold()).frame(width: 36, height: 36).background(Palette.well, in: .circle).buttonStyle(.plain).buttonRepeatBehavior(.enabled)
    }
}

/// Search the USDA list. Used to add a food or to correct a guess.
struct FoodSearch: View {
    var start = ""
    var pick: (USDAFood) -> Void
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var found: [USDAFood] = []

    var body: some View {
        NavigationStack {
            List(found) { f in
                Button { Feedback.play(.tap); pick(f); dismiss() } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(f.name)
                        if !store.settings.food.track.isEmpty { Text(store.settings.food.text(f.per100) + " per 100 g").font(.footnote).foregroundStyle(Palette.soft) }
                    }
                }
                .foregroundStyle(Palette.ink)
            }
            .overlay { if found.isEmpty && query.count > 1 { ContentUnavailableView.search(text: query) } }
            .formPage()
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Chicken burrito, white rice…")
            .barTitle("Choose a food")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .task(id: query) {
                try? await Task.sleep(for: .milliseconds(150))
                let q = query
                let hits = await Task.detached { Foods.table.search(q, limit: 30) }.value
                if !Task.isCancelled { found = hits }
            }
        }
        .onAppear { query = start }
    }
}

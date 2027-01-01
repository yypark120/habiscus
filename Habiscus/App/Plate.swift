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

    static func guess(_ image: UIImage, hint: String) async throws -> [Portion] {
        guard #available(iOS 27.0, *) else { return [] }
        // Upright and no bigger than the model needs.
        let k = min(1, 1024 / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * k, height: image.size.height * k)
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1; fmt.opaque = true
        let small = UIGraphicsImageRenderer(size: size, format: fmt).image { _ in image.draw(in: .init(origin: .zero, size: size)) }
        guard let cg = small.cgImage else { return [] }
        return try await PhotoGuess.guess(cg, hint: hint, table: Foods.table)
    }
}

/// One food with an editable weight. Tap the name to change which food it is.
struct PortionRow: View {
    @Binding var portion: Portion
    var change: () -> Void

    var body: some View {
        let f = portion.facts
        VStack(alignment: .leading, spacing: 8) {
            Button(action: change) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(portion.name).fontWeight(.medium)
                    Text("\(Int(f.calories.rounded())) cal · \(Int(f.protein)) g protein · \(Int(f.carbs)) g carbs · \(Int(f.fiber)) g fiber").font(.footnote).foregroundStyle(Palette.soft)
                }
                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityHint("Choose a different food")
            HStack(spacing: 8) {
                step("minus", "Less", -1)
                TextField("Grams", value: $portion.grams, format: .number.precision(.fractionLength(0))).keyboardType(.numberPad)
                    .multilineTextAlignment(.center).frame(width: 60).padding(.vertical, 6).background(Palette.well, in: .capsule).accessibilityLabel("Grams of \(portion.name)")
                Text("g").foregroundStyle(Palette.soft)
                step("plus", "More", 1)
                Spacer()
                Text("\((portion.grams / 28.35).formatted(.number.precision(.fractionLength(0...1)))) oz").font(.footnote).foregroundStyle(Palette.soft)
            }
        }
        .foregroundStyle(Palette.ink)
    }

    private func step(_ icon: String, _ label: String, _ way: Double) -> some View {
        Button("\(label) \(portion.name)", systemImage: icon) {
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
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var found: [USDAFood] = []

    var body: some View {
        NavigationStack {
            List(found) { f in
                Button { Feedback.play(.tap); pick(f); dismiss() } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(f.name)
                        Text("\(Int(f.per100.calories)) cal · \(Int(f.per100.protein)) g protein · \(Int(f.per100.fiber)) g fiber per 100 g").font(.footnote).foregroundStyle(Palette.soft)
                    }
                }
                .foregroundStyle(Palette.ink)
            }
            .overlay { if found.isEmpty && query.count > 1 { ContentUnavailableView.search(text: query) } }
            .scrollContentBackground(.hidden).background(Palette.page)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Chicken burrito, white rice…")
            .navigationTitle("Choose a food").navigationBarTitleDisplayMode(.inline)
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

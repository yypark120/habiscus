import CoreGraphics
import Foundation
#if canImport(FoundationModels)
import FoundationModels

/// Guesses what's on a plate from a photo, entirely on the phone.
/// Apple's on-device model names each food and its weight; the nutrition itself is looked up in
/// USDA's table, so the numbers always follow from a food and a weight you can correct.
@available(iOS 27.0, macOS 27.0, *)
enum PhotoGuess {
    @Generable struct Seen {
        @Guide(description: "Each different food or drink you can see", .maximumCount(8)) var foods: [Item]
    }
    @Generable struct Item {
        @Guide(description: "Plain common name with how it was cooked, like 'roasted broccoli', 'grilled chicken breast' or 'cheese pizza'") var name: String
        @Guide(description: "Percent of the plate or bowl's surface this food covers. All foods and empty space add up to 100.", .range(1...100)) var cover: Int
        @Guide(description: "Estimated weight of this food in grams", .range(5...900)) var grams: Int
    }
    @Generable struct Match {
        @Guide(description: "Number of the closest entry", .range(1...12)) var number: Int
    }

    enum Problem: Error { case unavailable, noFood, failed }

    static var ready: Bool { SystemLanguageModel.default.isAvailable && SystemLanguageModel.default.capabilities.contains(.vision) }

    static let instructions = """
        You estimate food portions from photos for a food diary. List every separate food you can see, including sauces, oil and drinks. \
        Combine the parts of one dish, such as a sandwich, into one item. Judge size against the plate: a dinner plate is about 27 cm wide. \
        For scale, a cup of cooked rice is 160 g, a chicken breast 130 g, an egg 50 g, a slice of pizza 110 g, a cup of leafy salad 40 g, a cup of cut fruit 150 g.
        """

    static func look(at image: CGImage, hint: String = "") async throws -> [(name: String, grams: Double, cover: Double)] {
        guard ready else { throw Problem.unavailable }
        let session = LanguageModelSession(instructions: instructions)
        let ask = hint.isEmpty ? "What foods are here, and how many grams of each?" : "What foods are here, and how many grams of each? The person says it is: \(hint)"
        let seen = try await session.respond(generating: Seen.self, options: .init(samplingMode: .greedy)) { ask; Attachment(image) }.content
        return seen.foods.map { ($0.name, Double($0.grams), Double($0.cover)) }
    }

    /// Picks the closest USDA entry from the search results.
    static func match(_ name: String, in table: FoodTable) async -> USDAFood? {
        let options = table.search(name, limit: 12)
        guard options.count > 1 else { return options.first }
        let list = options.enumerated().map { "\($0.offset + 1). \($0.element.name)" }.joined(separator: "\n")
        let session = LanguageModelSession(instructions: "You match a food to the closest entry in a list. Prefer the same food cooked the same way. If no detail is given, prefer the plainest entry.")
        let n = try? await session.respond(to: "Food: \(name)\n\n\(list)", generating: Match.self, options: .init(samplingMode: .greedy)).content.number
        return options[min(max((n ?? 1) - 1, 0), options.count - 1)]
    }

    static func guess(_ image: CGImage, hint: String = "", table: FoodTable) async throws -> [Portion] {
        let seen = try await look(at: image, hint: hint)
        let covered = max(seen.reduce(0) { $0 + $1.cover }, 100)
        var out: [Portion] = []
        for s in seen {
            guard let f = await match(s.name, in: table) else { continue }
            out.append(Portion(f, grams: Portion.estimate(said: s.grams, area: s.cover / covered, usual: f.usual)))
        }
        if out.isEmpty { throw Problem.noFood }
        return out
    }
}
#endif

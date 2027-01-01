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

    @Generable struct Weighed {
        @Guide(description: "One entry for each numbered food, in the same order", .maximumCount(12)) var foods: [Amount]
    }
    @Generable struct Amount {
        @Guide(description: "The food's number in the list", .range(1...12)) var number: Int
        @Guide(description: "Percent of the plate or bowl's surface this food covers", .range(1...100)) var cover: Int
        @Guide(description: "Estimated weight of this food in grams", .range(5...900)) var grams: Int
    }

    /// What each food someone typed weighs, going by the photo. The names stay theirs.
    static func weigh(_ foods: [(name: String, usual: Double)], in image: CGImage) async throws -> [Int: Double] {
        guard ready else { throw Problem.unavailable }
        let list = foods.enumerated().map { "\($0.offset + 1). \($0.element.name)" }.joined(separator: "\n")
        let session = LanguageModelSession(instructions: instructions)
        let said = try await session.respond(generating: Weighed.self, options: .init(samplingMode: .greedy)) {
            "The person says this plate holds exactly these foods:\n\(list)\nHow many grams of each are there?"; Attachment(image)
        }.content.foods
        let covered = Double(max(said.reduce(0) { $0 + $1.cover }, 100))
        var out: [Int: Double] = [:]
        for s in said where foods.indices.contains(s.number - 1) && out[s.number - 1] == nil {
            out[s.number - 1] = Portion.estimate(said: Double(s.grams), area: Double(s.cover) / covered, usual: foods[s.number - 1].usual)
        }
        return out
    }

    static func guess(_ image: CGImage, hint: String = "", table: FoodTable) async throws -> [Portion] {
        let seen = try await look(at: image, hint: hint)
        let covered = max(seen.reduce(0) { $0 + $1.cover }, 100)
        var out: [Portion] = []
        for s in seen {
            // "Sauce" next to "dumplings with sauce" is the same sauce.
            let w = FoodTable.words(s.name)
            if seen.contains(where: { w.isStrictSubset(of: FoodTable.words($0.name)) && FoodTable.dish($0.name).isDisjoint(with: w) }) { continue }
            // Plain search beat letting the model choose the entry: 94 against 110 calories off, on 30 weighed plates.
            guard let f = table.search(s.name, limit: 1).first else { continue }
            out.append(Portion(f, grams: Portion.estimate(said: s.grams, area: s.cover / covered, usual: f.usual)))
        }
        if out.isEmpty { throw Problem.noFood }
        return out
    }
}
#endif

import Foundation

/// A food from the USDA's FNDDS 2021–2023 table (public domain). Values are per 100 g.
struct USDAFood: Identifiable, Equatable {
    var name: String
    var per100: Nutrition
    /// USDA's weight for a serving when nobody says how much.
    var usual: Double
    var id: String { name }
    fileprivate var head: Set<String>, words: Set<String>, first: String

    init?(line: Substring) {
        let f = line.split(separator: "\t", omittingEmptySubsequences: false)
        guard f.count == 10 else { return nil }
        let n = f[1...].compactMap { Double($0) }
        guard n.count == 9 else { return nil }
        name = String(f[0])
        per100 = .init(calories: n[0], protein: n[1], carbs: n[2], fat: n[3], satFat: n[4], fiber: n[5], sugar: n[6], sodium: n[7])
        usual = n[8]
        words = FoodTable.words(name)
        // In "Fish, salmon, grilled" the food is the second part.
        var main = name[...]
        for family in ["Fish, ", "Wonton, ", "Potato, french", "Potato, hash"] where name.hasPrefix(family) { main = name.dropFirst(name.prefix { $0 != "," }.count + 2) }
        if FoodTable.words(String(main.prefix { $0 != "," })).isEmpty { main = name[...] }
        first = FoodTable.words(String(main.prefix { $0.isLetter })).first ?? ""
        head = FoodTable.words(String(main.prefix { $0 != "," && $0 != "(" }))
    }
}

/// One food on a plate, with its weight. What the photo guess produces and what you edit.
struct Portion: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var per100: Nutrition
    var grams: Double
    /// What the person called it, when they typed it.
    var said: String?
    var facts: Nutrition { per100 * (grams / 100) }

    init(_ f: USDAFood, grams: Double? = nil) { name = f.name; per100 = f.per100; self.grams = grams ?? f.usual }

    /// The model's own weights run about twice too high, worst on busy plates. This blends them with how much
    /// of the plate the food covers and USDA's usual serving. Fitted on 30 weighed plates from Nutrition5k.
    static func estimate(said: Double, area: Double, usual: Double) -> Double {
        let g = 0.65 * pow(max(said, 1), 0.25) * pow(max(area * 350, 1), 0.5) * pow(max(usual, 1), 0.25)
        return max(5, (g / 5).rounded() * 5)
    }
}

struct FoodTable {
    var foods: [USDAFood]
    private var rarity: [String: Double] = [:]

    init(text: String) {
        foods = text.split(whereSeparator: \.isNewline).compactMap(USDAFood.init(line:))
        var n: [String: Int] = [:]
        for f in foods { for w in f.words { n[w, default: 0] += 1 } }
        rarity = n.mapValues { log(Double(foods.count) / Double($0)) + 0.5 }
    }

    /// Lowercase words, singular, without filler.
    static func words(_ s: String) -> Set<String> {
        let filler: Set<String> = ["and", "with", "or", "the", "a", "of", "in", "as", "to", "ns", "nfs", "from", "on", "some", "piece", "slice", "side", "made"]
        let same = ["fries": "french fries", "veggies": "vegetable", "veg": "vegetable", "courgette": "zucchini", "capsicum": "pepper", "scrambled": "scrambled", "omelet": "omelet", "omelette": "omelet", "yoghurt": "yogurt", "greens": "greens", "burger": "hamburger", "mac": "macaroni", "boiled": "steamed", "potsticker": "dumpling", "potstickers": "dumpling", "gyoza": "dumpling", "mandu": "dumpling", "wontons": "wonton"]
        return Set(s.lowercased().split { !$0.isLetter }.map(String.init).filter { $0.count > 1 && !filler.contains($0) }
            .flatMap { (same[$0] ?? $0).split(separator: " ").map(String.init) }.map(singular))
    }
    private static func singular(_ w: String) -> String {
        if w.count > 4, w.hasSuffix("ies") { return w.dropLast(3) + "y" }
        if w.count > 4, w.hasSuffix("oes") { return String(w.dropLast(2)) }
        if w.count > 3, w.hasSuffix("s"), !w.hasSuffix("ss"), !w.hasSuffix("us") { return String(w.dropLast()) }
        return w
    }

    private static let unusual = words("meatless tail back feet neck")
    /// What a bare word means when USDA files it under another name.
    private static let plain: [(Set<String>, String)] = [
        ("toast", "Bread, white, toasted"), ("egg", "Egg, whole, cooked, NS as to cooking method"),
        ("spring roll", "Egg roll, with beef and/or pork"), ("vegetable spring roll", "Egg roll, meatless"), ("tofu", "Soybean curd"),
    ].map { (words($0.0), $0.1) }
    private static let meat = words("meat pork beef chicken turkey shrimp lamb ham sausage fish")
    private static let plants = words("vegetable vegetarian vegan tofu meatless")

    /// The word that says what a food is, usually the last: "pork dumplings" and "dumplings with sauce" are both dumplings.
    static func dish(_ name: String) -> Set<String> {
        var s = name.lowercased()[...]
        for join in [" with ", " in ", " on ", " topped ", ","] { if let r = s.range(of: join), !words(String(s[..<r.lowerBound])).isEmpty { s = s[..<r.lowerBound] } }
        return s.split(separator: " ").last { !words(String($0)).isEmpty }.map { words(String($0)) } ?? []
    }

    /// Whether one entry has every word, so "macaroni and cheese" stays one food.
    func hasWhole(_ name: String) -> Bool {
        let q = Self.words(name)
        return foods.contains { q.isSubset(of: $0.words) && !q.isDisjoint(with: $0.head) }
    }

    /// Best matches first. Rare words count for more, and so do words before the first comma,
    /// where USDA puts the food itself.
    func search(_ query: String, limit: Int = 25) -> [USDAFood] {
        let q = Self.words(query)
        guard !q.isEmpty else { return [] }
        let dish = Self.dish(query)
        let plain = Self.plain.first { $0.0 == q }?.1
        let all = q.reduce(0) { $0 + (rarity[$1] ?? 6) }
        return foods.compactMap { f -> (Double, USDAFood)? in
            let hit = q.intersection(f.words)
            if f.name == plain { return (9, f) }
            guard !hit.isEmpty else { return nil }
            let matched = hit.reduce(0) { $0 + (rarity[$1] ?? 0) } + hit.intersection(f.head).reduce(0) { $0 + (rarity[$1] ?? 0) * 0.5 }
            let extraHead = f.head.subtracting(q).reduce(0) { $0 + (rarity[$1] ?? 0) }
            let extra = f.words.subtracting(q).count
            // "NFS" and "NS as to" mark USDA's generic entry, the right guess when details are unknown.
            let generic = f.name.contains("NFS") || f.name.contains("NS as to") ? 0.06 : 0
            let odd = ["baby food", "toddler", "human milk", "formula"].contains { f.name.lowercased().contains($0) } ? 1.0 : 0
            // Real entries, but not what someone means unless they say so.
            let unusual = f.words.subtracting(q).isDisjoint(with: Self.unusual) ? 0 : 0.3
            // "Pork dumplings" has meat in it, and nothing is fried unless they say so.
            let name = f.name.lowercased()
            let wrong = (name.contains("no meat") && (!q.isDisjoint(with: Self.meat) || q.isDisjoint(with: Self.plants)) ? 0.9 : 0) + (dish.isDisjoint(with: f.words) ? 0.5 : 0) + (f.words.contains("fried") && !q.contains("fried") ? 0.15 : 0)
                + (Self.meat.contains(f.first) && !q.contains(f.first) ? 0.4 : 0)
            return (matched / all - wrong - unusual - extraHead / all * 0.35 - Double(extra) * 0.02 + generic + (q.contains(f.first) ? 0.1 : 0) - odd, f)
        }
        .sorted { ($0.0, $1.1.name.count) > ($1.0, $0.1.name.count) }
        .prefix(limit).map(\.1)
    }
}

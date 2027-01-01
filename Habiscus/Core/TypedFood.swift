import Foundation

/// A food someone typed, like "2 eggs" or "150 g white rice", before it's looked up.
struct TypedFood: Equatable {
    var name: String
    var count: Double?
    /// Set when they gave a weight, or an amount with a known weight such as a cup or an egg.
    var grams: Double?

    /// Splits what was typed into foods. Commas always split. "And" and "with" split unless the words belong to one dish.
    static func read(_ text: String, in table: FoodTable) -> [TypedFood] {
        text.split(whereSeparator: { ",;\n+&•".contains($0) }).flatMap { split(String($0), table) }.map(parse).filter { !FoodTable.words($0.name).isEmpty }
    }

    private static func split(_ s: String, _ table: FoodTable) -> [String] {
        for joint in [" with ", " and ", " plus "] {
            guard let r = s.range(of: joint, options: .caseInsensitive) else { continue }
            let left = String(s[..<r.lowerBound]), right = String(s[r.upperBound...])
            if table.hasWhole(parse(s).name) || oneDish(parse(left), parse(right)) { continue }
            return split(left, table) + split(right, table)
        }
        return [s]
    }

    private static let dishes = FoodTable.words("dumpling wonton potsticker gyoza mandu sandwich sub wrap burrito taco quesadilla enchilada pizza calzone omelet pie casserole roll bun burger curry stew soup stir lasagna ravioli risotto kebab skewer empanada croissant bagel toast muffin smoothie salad")
    /// "Pork and vegetable dumplings" is one food, and "steak and salad" is two.
    private static func oneDish(_ a: TypedFood, _ b: TypedFood) -> Bool {
        let last = b.name.split(separator: " ").last.map { FoodTable.words(String($0)) } ?? []
        return b.count == nil && b.grams == nil && a.name.split(separator: " ").count == 1 && b.name.split(separator: " ").count > 1 && !last.isDisjoint(with: dishes) && FoodTable.words(a.name).isDisjoint(with: dishes)
    }

    private static let numbers: [String: Double] = ["a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "dozen": 12, "half": 0.5, "couple": 2, "½": 0.5, "¼": 0.25, "¾": 0.75, "⅓": 1 / 3, "⅔": 2 / 3]
    private static let weights: [String: Double] = ["g": 1, "gram": 1, "grams": 1, "kg": 1000, "oz": 28.35, "ounce": 28.35, "ounces": 28.35, "lb": 453.6, "lbs": 453.6, "pound": 453.6, "pounds": 453.6, "ml": 1, "tbsp": 15, "tablespoon": 15, "tablespoons": 15, "tsp": 5, "teaspoon": 5, "teaspoons": 5]
    /// Foods people count, in grams each, where USDA's serving is several of them.
    private static let each: [(String, Double)] = [("egg", 50), ("nugget", 16), ("dumpling", 25), ("wonton", 15), ("potsticker", 25), ("gyoza", 20), ("mandu", 30), ("meatball", 30), ("wing", 35), ("strawberry", 12), ("grape", 5), ("blueberry", 1.5), ("almond", 1.2), ("cracker", 4), ("shrimp", 12), ("bacon", 8), ("cookie", 30), ("pancake", 40), ("cherry", 8)]

    private static func number(_ w: String) -> Double? {
        if let n = numbers[w] ?? Double(w) { return n }
        let f = w.split(separator: "/").compactMap { Double($0) }
        return w.contains("/") && f.count == 2 && f[1] > 0 ? f[0] / f[1] : nil
    }

    static func parse(_ s: String) -> TypedFood {
        // "200g" and "(200 g)" read the same as "200 g".
        let spaced = s.replacing(#/[()~]/#, with: " ").replacing(#/(\d)([A-Za-z½¼¾⅓⅔])/#) { "\($0.output.1) \($0.output.2)" }
        var w = spaced.split(separator: " ").map(String.init)
        func low(_ i: Int) -> String { i < w.count ? w[i].lowercased().trimmingCharacters(in: ["."]) : "" }
        while ["about", "around", "some", "roughly", "approximately"].contains(low(0)) { w.removeFirst() }
        // "Chicken 200 g"
        if w.count > 2, let n = Double(low(w.count - 2)), let k = weights[low(w.count - 1)] { return .init(name: w.dropLast(2).joined(separator: " "), grams: n * k) }
        guard w.count > 1, var n = number(low(0)) else { return .init(name: w.joined(separator: " ")) }
        var used = 1
        if low(1) == "a" || low(1) == "dozen" || low(1) == "couple", let m = number(low(1)) { n *= m; used = 2 }
        else if n >= 1, let part = number(low(1)), part < 1 { n += part; used = 2 }
        let unit = low(used), rest = { (k: Int) in let r = w.dropFirst(k); return (r.first?.lowercased() == "of" ? r.dropFirst() : r).joined(separator: " ") }
        if let k = weights[unit], w.count > used + 1 { return .init(name: rest(used + 1), grams: n * k) }
        if ["cup", "cups"].contains(unit), w.count > used + 1 { let r = rest(used + 1); return .init(name: r, grams: n * cup(r)) }
        if ["slice", "slices", "piece", "pieces", "bowl", "bowls", "plate", "plates", "serving", "servings", "glass", "glasses", "can", "cans", "scoop", "scoops", "bottle", "bottles"].contains(unit), w.count > used + 1 {
            let r = rest(used + 1); return .init(name: r, count: n, grams: unit.hasPrefix("piece") || unit.hasPrefix("slice") ? one(r).map { $0 * n } : nil)
        }
        let r = rest(used)
        // "A salad" says nothing about how much.
        return .init(name: r, count: n, grams: one(r).map { $0 * n })
    }

    private static func one(_ name: String) -> Double? {
        // Only when it's the last word: "3 egg rolls" aren't eggs.
        guard let last = name.split(separator: " ").last.map({ FoodTable.words(String($0)) }) else { return nil }
        return each.first { !FoodTable.words($0.0).isDisjoint(with: last) }?.1
    }
    private static func cup(_ name: String) -> Double {
        let w = FoodTable.words(name)
        if !w.isDisjoint(with: FoodTable.words("milk juice coffee tea soda water soup broth smoothie lemonade")) { return 240 }
        return w.isDisjoint(with: FoodTable.words("lettuce spinach salad kale arugula")) ? 160 : 40
    }
}

extension Portion {
    /// How much of a typed food there is: what they said, else what the photo shows, else USDA's usual serving.
    init(_ t: TypedFood, _ f: USDAFood, seen: Double? = nil) {
        let n = t.count ?? 1
        self.init(f, grams: max(1, (t.grams ?? (n == 1 ? seen : nil) ?? f.usual * n).rounded()))
        said = t.name.prefix(1).uppercased() + t.name.dropFirst()
    }
}

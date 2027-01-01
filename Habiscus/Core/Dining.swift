import Foundation

enum DiningHall: String, Codable, CaseIterable, Identifiable {
    case mosherJordan = "mosher-jordan", bursley, eastQuad = "east-quad", markley, northQuad = "north-quad", southQuad = "south-quad"
    case twigs = "twigs-at-oxford", wolverineVillage = "wolverine-village-dining-hall"
    var id: String { rawValue }
    var label: String {
        switch self {
        case .mosherJordan: "Mosher-Jordan"
        case .bursley: "Bursley"
        case .eastQuad: "East Quad"
        case .markley: "Markley"
        case .northQuad: "North Quad"
        case .southQuad: "South Quad"
        case .twigs: "Twigs at Oxford"
        case .wolverineVillage: "Wolverine Village"
        }
    }
}

struct Nutrition: Codable, Equatable {
    var calories = 0.0, protein = 0.0, carbs = 0.0, fat = 0.0, satFat = 0.0, fiber = 0.0, sugar = 0.0, sodium = 0.0
    static func + (a: Self, b: Self) -> Self {
        .init(calories: a.calories + b.calories, protein: a.protein + b.protein, carbs: a.carbs + b.carbs, fat: a.fat + b.fat,
              satFat: a.satFat + b.satFat, fiber: a.fiber + b.fiber, sugar: a.sugar + b.sugar, sodium: a.sodium + b.sodium)
    }
    static func * (a: Self, k: Double) -> Self {
        .init(calories: a.calories * k, protein: a.protein * k, carbs: a.carbs * k, fat: a.fat * k,
              satFat: a.satFat * k, fiber: a.fiber * k, sugar: a.sugar * k, sodium: a.sodium * k)
    }
}

/// One dish as Michigan Dining lists it. All numbers are per serving.
struct FoodItem: Codable, Equatable, Identifiable {
    var name: String, station: String, serving: String
    /// False for things like made-to-order sandwiches, which have no published facts.
    var hasFacts: Bool
    var calories: Double, protein: Double, carbs: Double, fat: Double, satFat: Double, fiber: Double, sugar: Double, sodium: Double
    var traits: [String], allergens: [String]

    var id: String { station + "/" + name }
    var facts: Nutrition { .init(calories: calories, protein: protein, carbs: carbs, fat: fat, satFat: satFat, fiber: fiber, sugar: sugar, sodium: sodium) }
    var grams: Double? { serving.firstMatch(of: #/\((\d+)\s*g\)/#).flatMap { Double($0.1) } }
    var isFried: Bool { allergens.contains { $0.localizedCaseInsensitiveContains("fried") } }

    /// A whole meal in itself: one is plenty, and it already comes with bread.
    var isHandheld: Bool {
        let w = name.lowercased()
        return ["burger", "sandwich", "pizza", "wrap", "taco", "burrito", "quesadilla", "croissant", "sub", "hot dog", "gyro", "panini", "calzone", "cheese bread"].contains { w.contains($0) }
    }

    private func says(_ words: [String]) -> Bool { let n = name.lowercased(); return words.contains { n.contains($0) } }
    var isFruit: Bool {
        says(["apple", "banana", "berries", "berry", "melon", "orange", "grape", "pineapple", "mango", "peach", "pear", "kiwi", "plum", "fruit"]) && !says(["juice", "sauce", "crisp", "syrup", "jam", "jelly", "sweet", "glaze", "yogurt", "pancake", "waffle"])
    }
    /// Desserts, sweet breakfasts and sugary drinks, plus anything over 12 g of sugar that isn't fruit.
    /// Labels here give total sugar only, so this is a judgment from the name and that number.
    var isSweet: Bool {
        says(["cookie", "brownie", "muffin", "donut", "doughnut", "cake", "pie", "syrup", "sugar", "sprinkle", "ice cream", "pudding", "cobbler", "frosting", "waffle", "french toast", "danish", "cinnamon roll", "scone", "granola", "juice", "lemonade", "soda", "candy", "chocolate", "candied", "crisp topping"])
            && !says(["sugar snap", "pot pie", "shepherd"]) || (sugar > 12 && !isFruit)
    }
    /// Estimated grams of cooking oil per serving. Vegetables, grains and tofu-free sides have almost no fat
    /// of their own, so theirs is counted; for mains only fried or creamy dishes are.
    var oil: Double {
        if isFried || says(["fried", "fries", "crispy", "tempura", "wings", "nugget", "tots", "hash brown", "alfredo", "chips"]) { return fat }
        return role == .main ? max(0, fat - protein) * 0.5 : max(0, fat - 1)
    }

    enum Role { case main, vegetable, starch, skip }
    var role: Role {
        let words = name.lowercased(), weight = grams ?? 100
        if !hasFacts || calories < 5 || station.localizedCaseInsensitiveContains("bakery") { return .skip }
        if protein >= 7, protein * 4 >= calories * 0.16 { return .main }
        if ["pickled", "green onion", "chopped", "relish", "jalapeno", "salsa", "sauce", "dressing", "gravy"].contains(where: { words.contains($0) }) { return .skip }
        // Sauces, dressings and toppings come in tiny servings.
        if weight < 45 { return .skip }
        if calories <= 110, sugar <= 12, calories / weight < 0.9, carbs < 16 { return .vegetable }
        if carbs * 4 >= calories * 0.4, calories <= 320 { return .starch }
        return .skip
    }
}

struct HallMeal: Codable, Equatable { var name: String; var items: [FoodItem] }

struct HallMenu: Codable, Equatable {
    var slug: String
    var meals: [HallMeal]?
    var error: String?
    var hall: DiningHall? { DiningHall(rawValue: slug) }
    static func parse(_ json: String) throws -> [HallMenu] { try JSONDecoder().decode([HallMenu].self, from: Data(json.utf8)) }
}

struct FoodPlanSettings: Codable, Equatable {
    var hall = DiningHall.mosherJordan
    /// Daily burn as a multiple of resting burn.
    var activity = 1.5
    /// Calories under the daily burn.
    var deficit = 500
    /// Words that rule a dish out, matched against its name and allergens.
    var avoid: [String] = []
    /// Most of the day's calories that should come from carbs, 0 to 1.
    var carbShare = 0.35
    var skipSweets = true
    var lessOil = true
}

/// What one meal should come to. Carbs are a ceiling, not a goal.
struct MealAim: Equatable { var calories: Double, protein: Double, carbs: Double }

struct Targets: Equatable {
    var resting: Int, burn: Int, calories: Int, protein: Int, carbs: Int, fat: Int, fiber: Int
    /// True when the deficit was trimmed so the target stays at or above resting burn.
    var floored: Bool

    /// Resting burn is Katch-McArdle, which uses lean mass: 370 + 21.6 × kg. Lean mass is the Boer estimate from
    /// weight and height, averaged over its two versions (male and female). Protein is 2 g per kg of body
    /// weight, to hold on to muscle in a deficit. Fiber is 14 g per 1,000 calories, and at least 30 g. Carbs follow the chosen share, and fat is the rest.
    /// True when there's no cut because the weight is already low for the height.
    var holding = false

    init(weightLb: Double, heightIn: Double, plan: FoodPlanSettings) {
        let kg = weightLb * 0.45359237
        let lean = min(max(0.3295 * kg + 0.37 * heightIn * 2.54 - 33.75, kg * 0.5), kg * 0.95)
        let rest = 370 + 21.6 * lean, out = rest * plan.activity
        func tens(_ x: Double) -> Int { Int((x / 10).rounded()) * 10 }
        holding = weightLb * 703 / (heightIn * heightIn) < 20
        let wanted = out - (holding ? 0 : Double(plan.deficit))
        resting = tens(rest); burn = tens(out); floored = wanted < rest
        calories = tens(max(wanted, rest))
        protein = Int((kg * 2 / 5).rounded()) * 5
        carbs = Int((Double(calories) * plan.carbShare / 4 / 5).rounded()) * 5
        fiber = max(30, Int((Double(calories) * 0.014 / 5).rounded()) * 5)
        fat = max(0, (calories - protein * 4 - carbs * 4) / 9)
    }
    var poundsPerWeek: Double { Double(burn - calories) * 7 / 3500 }
}

struct PlateItem: Equatable, Identifiable {
    var food: FoodItem
    var servings: Double
    var id: String { food.id }
}

struct Plate: Equatable {
    var items: [PlateItem]
    var total: Nutrition { items.reduce(Nutrition()) { $0 + $1.food.facts * $1.servings } }
    var title: String { items.map { $0.servings == 1 ? $0.food.name : "\($0.food.name) ×\($0.servings.formatted())" }.joined(separator: ", ") }
}

enum MealPlanner {
    /// Rough end of service in minutes after midnight, used to stop planning a meal that's over.
    private static let ends = ["Breakfast": 660, "Brunch": 900, "Lunch": 900, "Dinner": 1260]
    private static let weight = ["Breakfast": 0.25, "Brunch": 0.35, "Lunch": 0.35, "Dinner": 0.40]

    /// Calories and protein to aim for at one meal: what's left today, shared among the meals still to come.
    static func aim(for meal: String, served: [String], eaten: [Meal], targets: Targets, minuteNow: Int?) -> MealAim {
        let done = Set(eaten.compactMap(\.slot))
        let open = served.filter { m in m == meal || (!done.contains(m) && (minuteNow.map { $0 < (ends[m] ?? 1440) } ?? true)) }
        let share = (weight[meal] ?? 0.33) / max(open.reduce(0) { $0 + (weight[$1] ?? 0.33) }, 0.01)
        let others = eaten.filter { $0.slot != meal }
        let calories = Double(targets.calories) - others.reduce(0) { $0 + Double($1.calories ?? 0) }
        let protein = Double(targets.protein) - others.reduce(0) { $0 + ($1.protein ?? 0) }
        let carbs = Double(targets.carbs) - others.reduce(0) { $0 + ($1.carbs ?? 0) }
        return MealAim(calories: min(max(calories * share, 300), 950), protein: min(max(protein * share, 20), 65), carbs: max(carbs * share, 20))
    }

    static func allowed(_ f: FoodItem, plan: FoodPlanSettings) -> Bool {
        if plan.skipSweets && f.isSweet { return false }
        let avoid = plan.avoid
        let text = ([f.name] + f.allergens).joined(separator: " ").lowercased()
        return !avoid.contains { w in let t = w.trimmingCharacters(in: .whitespaces).lowercased(); return !t.isEmpty && text.contains(t) }
    }

    private struct Part { var item: PlateItem, facts: Nutrition, oil: Double, veg: Bool, handheld: Bool
        init(_ f: FoodItem, _ n: Double) { item = .init(food: f, servings: n); facts = f.facts * n; oil = f.oil * n; veg = f.role == .vegetable; handheld = f.isHandheld }
    }

    /// Lower is better. Zero would be a perfect fit.
    private static func score(_ t: Nutrition, veg: Bool, aim: MealAim) -> Double {
        let off = (t.calories - aim.calories) / aim.calories
        return abs(off) * (off > 0 ? 4 : 3) + max(0, aim.protein - t.protein) / aim.protein * 5 + max(0, t.carbs - aim.carbs) / aim.carbs * 2 + (veg ? 0 : 0.7) - min(t.fiber, 12) / 12 * 0.6
            + max(0, t.satFat - 8) / 10 * 0.5 + max(0, t.sodium - 1000) / 1000 * 0.5
    }
    private static func cost(_ p: Part?, _ plan: FoodPlanSettings) -> Double {
        p.map { 0.08 + ($0.item.servings > 1 ? 0.06 : 0) + $0.oil * (plan.lessOil ? 0.05 : 0.01) } ?? 0
    }

    /// Best plates first, each built around a different main dish: a main, sometimes a second protein,
    /// a vegetable and a starch. At most one sandwich, burger or pizza, and no starch beside it.
    static func plates(_ items: [FoodItem], aim: MealAim, plan: FoodPlanSettings = .init(), limit: Int = 6) -> [Plate] {
        var seen = Set<String>()
        let ok = items.filter { allowed($0, plan: plan) && seen.insert($0.name).inserted }
        func pick(_ r: FoodItem.Role, _ n: Int, _ by: (FoodItem) -> Double) -> [FoodItem] { Array(ok.filter { $0.role == r }.sorted { by($0) > by($1) }.prefix(n)) }
        let greasy = plan.lessOil ? 1.0 : 0.2
        let mains = pick(.main, 14) { $0.protein / max($0.calories, 1) - $0.oil * greasy / 200 }
        let veg = pick(.vegetable, 6) { $0.fiber - $0.calories / 60 - $0.sodium / 500 - $0.oil * greasy / 2 }
        let starch = pick(.starch, 10) { ($0.isHandheld ? -50 : 0) + $0.fiber + $0.protein / 3 - $0.satFat - $0.oil * greasy / 2 }.filter { !$0.isHandheld }
        let vegs: [Part?] = [nil] + veg.flatMap { [Part($0, 1), Part($0, 2)] }
        let starches: [Part?] = [nil] + starch.flatMap { [Part($0, 1), Part($0, 2)] }
        let singles = mains.map { Part($0, 1) }, zero = Nutrition()

        var best: [(Double, Plate)] = []
        for m in singles {
            var top = Double.infinity, parts: [Part] = []
            let firsts = m.handheld ? [m] : [m, Part(m.item.food, 2)]
            let seconds: [Part?] = [nil] + singles.filter { $0.item.id != m.item.id && !($0.handheld || m.handheld) }
            for a in firsts { for b in seconds {
                let ab = a.facts + (b?.facts ?? zero), abCost = cost(a, plan) + cost(b, plan) + (b == nil ? 0 : 0.35)
                for v in vegs {
                    let abv = ab + (v?.facts ?? zero), c0 = abCost + cost(v, plan)
                    for c in starches where !(a.handheld && c != nil) {
                        let x = score(abv + (c?.facts ?? zero), veg: v != nil, aim: aim) + c0 + cost(c, plan)
                        if x < top { top = x; parts = [a, b, v, c].compactMap { $0 } }
                    }
                }
            } }
            if !parts.isEmpty { best.append((top, Plate(items: parts.map(\.item)))) }
        }
        var used = Set<Set<String>>()
        return best.sorted { $0.0 < $1.0 }.map(\.1).filter { used.insert(Set($0.items.map(\.id))).inserted }.prefix(limit).map { $0 }
    }

    /// How well a hall's best plate fits, for ranking halls. Lower is better.
    static func fit(_ p: Plate, aim: MealAim, plan: FoodPlanSettings = .init()) -> Double {
        score(p.total, veg: p.items.contains { $0.food.role == .vegetable }, aim: aim) + p.items.reduce(0) { $0 + cost(Part($1.food, $1.servings), plan) }
    }
}

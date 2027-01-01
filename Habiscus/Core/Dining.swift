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
    /// How much food `n` servings is, in the units the dining hall uses: "3 oz", "1½ cups", "2 slices".
    func portion(_ n: Double = 1) -> String {
        let bare = serving.replacing(#/\(.*?\)/#, with: "").replacing(#/(?i)\bservings?\b/#, with: "").trimmingCharacters(in: .whitespaces).lowercased()
        let grams = grams.map { "\(Int(($0 * n).rounded())) g" }
        var amount = n, unit = bare
        if let m = bare.firstMatch(of: #/^(\d+(?:\.\d+)?)(?:\s*\/\s*(\d+))?\s*/#) {
            amount = n * (Double(m.1) ?? 1) / max(m.2.flatMap { Double($0) } ?? 1, 1)
            unit = String(bare[m.range.upperBound...])
        } else if bare.hasSuffix("s"), let grams { return grams } // "Pieces (89g)" doesn't say how many
        if unit.isEmpty { return grams ?? (n == 1 ? "1 serving" : "\(n.formatted()) servings") }
        if unit == "ounce" || unit == "ounces" { unit = "oz" }
        if amount > 1, unit != "oz", !unit.hasSuffix("s"), !unit.contains(" ") {
            unit = unit.hasSuffix("ch") || unit.hasSuffix("sh") ? unit + "es" : unit.hasSuffix("ty") || unit.hasSuffix("ry") ? unit.dropLast() + "ies" : unit + "s"
        }
        let whole = amount.rounded(.down), part = ["¼": 0.25, "⅓": 1.0 / 3, "½": 0.5, "⅔": 2.0 / 3, "¾": 0.75].first { abs($0.value - (amount - whole)) < 0.01 }?.key
        let number = part.map { (whole > 0 ? "\(Int(whole))" : "") + $0 } ?? amount.formatted(.number.precision(.fractionLength(0...2)))
        return number + " " + unit
    }
    /// Grams as they count toward a full plate. Soup is mostly water, so half.
    var bulk: Double { (grams ?? 100) * (name.localizedCaseInsensitiveContains("soup") ? 0.5 : 1) }
    var isFried: Bool { allergens.contains { $0.localizedCaseInsensitiveContains("fried") } }

    /// A whole meal in itself: one is plenty, and it already comes with bread.
    var isHandheld: Bool {
        let w = name.lowercased()
        return ["burger", "sandwich", "pizza", "wrap", "taco", "burrito", "quesadilla", "croissant", "sub", "hot dog", "gyro", "panini", "calzone", "cheese bread"].contains { w.contains($0) }
    }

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

/// How much you like to eat at one meal. It moves calories between meals and limits how much goes on the plate.
enum MealSize: String, Codable, CaseIterable, Identifiable {
    case lighter, normal, heavier
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    /// This meal's share of the day next to a normal one.
    var share: Double { self == .lighter ? 0.7 : self == .heavier ? 1.3 : 1 }
    /// Servings of main dishes, of everything together, and grams of food that make a comfortable plate.
    var entrees: Double { self == .lighter ? 1 : 2 }
    var servings: Double { self == .lighter ? 3 : self == .heavier ? 5 : 4 }
    var grams: Double { self == .lighter ? 280 : self == .heavier ? 520 : 400 }
}

struct FoodPlanSettings: Codable, Equatable {
    var hall = DiningHall.mosherJordan
    /// Off for anyone who doesn't eat at Michigan Dining.
    var menus = true
    /// Daily burn as a multiple of resting burn.
    var activity = 1.5
    /// Calories under the daily burn, or over it when negative. None unless you choose one.
    var deficit = 0
    /// Words that rule a dish out, matched against its name and allergens.
    var avoid: [String] = []
    var diets: [Diet] = []
    /// Most of the day's calories that should come from carbs, 0 to 1.
    var carbShare = 0.35
    /// Count carbs without fiber.
    var netCarbs = false
    var skipSweets = true
    var lessOil = true
    /// Your own daily numbers. Nil means worked out for you.
    var own: [String: Int] = [:]
    /// Which numbers to show. None hides every number about food.
    var track: [Nutrient] = [.calories, .protein, .carbs, .fiber]
    /// Meals the day's calories are split between.
    var eats = ["Breakfast", "Lunch", "Dinner"]
    /// How big each meal should be, by name. Normal when not set.
    var sizes: [String: MealSize] = [:]
    /// Calories kept back for snacks.
    var snacks = 0
    /// Rules in your own words, shown beside "Stuck to my plan".
    var rules: [String] = []
    /// Offer to guess the foods in a photo. Off takes the button away and keeps the model out of everything you type.
    var photoGuess = true

    func own(_ n: Nutrient) -> Int? { own[n.rawValue] }
    func size(_ meal: String) -> MealSize { sizes[meal] ?? (meal == "Brunch" ? sizes["Lunch"] : nil) ?? .normal }
    var style: EatingStyle {
        if own(.carbs) != nil { return .own }
        return EatingStyle.allCases.first { $0.share == carbShare && ($0 == .keto) == netCarbs } ?? .own
    }
    /// Whether you eat this meal. Brunch stands in for breakfast or lunch.
    func has(_ meal: String) -> Bool { meal == "Brunch" ? eats.contains("Breakfast") || eats.contains("Lunch") : eats.contains(meal) || !["Breakfast", "Lunch", "Dinner"].contains(meal) }
    func carbs(_ n: Nutrition) -> Double { netCarbs ? max(0, n.carbs - n.fiber) : n.carbs }
    /// "520 cal · 38 g protein", with only the numbers being tracked.
    func text(_ n: Nutrition, only: [Nutrient]? = nil) -> String {
        (only ?? track).filter(track.contains).map { k in
            k == .calories ? "\(Int(n.calories.rounded())) cal" : "\(Int(k == .carbs ? carbs(n) : k.amount(n))) \(k.unit) \(k == .carbs && netCarbs ? "net carbs" : k.rawValue)"
        }.joined(separator: " · ")
    }
}

/// What one meal should come to. Carbs are a ceiling, not a goal.
struct MealAim: Equatable { var calories: Double, protein: Double, carbs: Double; var sodium = 1000.0; var sugar: Double?; var size = MealSize.normal }

struct Targets: Equatable {
    var resting: Int, burn: Int, calories: Int, protein: Int, carbs: Int, fat: Int, fiber: Int, sodium: Int
    /// Only when you set one. Menus give total sugar, and there's no standard limit for that.
    var sugar: Int?
    /// True when the target was raised to stay at or above resting burn.
    var floored: Bool

    /// Resting burn is Katch-McArdle, which uses lean mass: 370 + 21.6 × kg. Lean mass is the Boer estimate from
    /// weight and height, averaged over its two versions (male and female). Protein is 2 g per kg of body
    /// weight, to hold on to muscle in a deficit. Fiber is 14 g per 1,000 calories, and at least 30 g. Carbs follow the chosen share, and fat is the rest.
    /// True when there's no cut because the weight is already low for the height.
    var holding = false

    /// Your own numbers replace any of these, but never take calories below resting burn. If protein, carbs and fat
    /// are all your own they may not add up to the calories, which `sumOfParts` shows.
    init(weightLb: Double, heightIn: Double, plan: FoodPlanSettings) {
        func own(_ n: Nutrient, _ range: ClosedRange<Int>) -> Int? { plan.own(n).map { min(max($0, range.lowerBound), range.upperBound) } }
        let kg = weightLb * 0.45359237
        let lean = min(max(0.3295 * kg + 0.37 * heightIn * 2.54 - 33.75, kg * 0.5), kg * 0.95)
        let rest = 370 + 21.6 * lean, out = rest * plan.activity
        func tens(_ x: Double) -> Int { Int((x / 10).rounded()) * 10 }
        holding = weightLb * 703 / (heightIn * heightIn) < 20
        let chosen = own(.calories, 0...8000).map(Double.init) ?? (out - Double(plan.deficit))
        let wanted = holding ? max(chosen, out) : chosen
        resting = tens(rest); burn = tens(out); floored = wanted < rest
        calories = tens(max(wanted, rest))
        protein = own(.protein, 10...500) ?? Int((kg * 2 / 5).rounded()) * 5
        fiber = own(.fiber, 0...150) ?? max(30, Int((Double(calories) * 0.014 / 5).rounded()) * 5)
        let share = Int((Double(calories) * plan.carbShare / 4 / 5).rounded()) * 5
        if let f = own(.fat, 0...500) {
            fat = f; carbs = own(.carbs, 0...1200) ?? max(0, min(share, (calories - protein * 4 - f * 9) / 4))
        } else {
            carbs = own(.carbs, 0...1200) ?? share
            fat = max(0, (calories - protein * 4 - carbs * 4) / 9)
        }
        sodium = own(.sodium, 200...10000) ?? 2300
        sugar = own(.sugar, 0...500)
    }
    /// Below zero when gaining.
    var poundsPerWeek: Double { Double(burn - calories) * 7 / 3500 }
    var sumOfParts: Int { protein * 4 + carbs * 4 + fat * 9 }
    func amount(_ n: Nutrient) -> Int? {
        switch n {
        case .calories: calories
        case .protein: protein
        case .carbs: carbs
        case .fat: fat
        case .fiber: fiber
        case .sugar: sugar
        case .sodium: sodium
        }
    }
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

extension Meal {
    init(_ p: Plate, slot: String, at: Date) {
        let t = p.total
        self.init(at: at, name: p.title, calories: Int(t.calories.rounded()), protein: t.protein, carbs: t.carbs, fat: t.fat, fiber: t.fiber, sugar: t.sugar, sodium: t.sodium, slot: slot)
    }
}

enum MealPlanner {
    /// Rough end of service in minutes after midnight, used to stop planning a meal that's over.
    private static let ends = ["Breakfast": 660, "Brunch": 900, "Lunch": 900, "Dinner": 1260]
    private static let weight = ["Breakfast": 0.25, "Brunch": 0.35, "Lunch": 0.35, "Dinner": 0.40]

    private static func isOpen(_ m: String, _ minuteNow: Int?) -> Bool { minuteNow.map { $0 < (ends[m] ?? 1440) } ?? true }

    /// Meals you eat that the hall doesn't serve. Brunch stands in for breakfast and lunch.
    static func unserved(_ served: [String], plan: FoodPlanSettings) -> [String] {
        plan.eats.filter { !served.contains($0) && !(served.contains("Brunch") && ["Breakfast", "Lunch"].contains($0)) }
    }
    /// Every meal to show for a day, in the order they come.
    static func meals(_ served: [String], plan: FoodPlanSettings) -> [String] {
        let order = ["Breakfast", "Brunch", "Lunch", "Dinner"], all = served + unserved(served, plan: plan)
        return order.filter(all.contains) + all.filter { !order.contains($0) }
    }

    /// The first meal still to come that the hall serves, you eat and you haven't logged.
    static func next(served: [String], eaten: [Meal], minuteNow: Int?, plan: FoodPlanSettings = .init()) -> String? {
        let done = Set(eaten.compactMap(\.slot))
        return served.first { plan.has($0) && !done.contains($0) && !($0 == "Brunch" && done.contains("Lunch")) && isOpen($0, minuteNow) }
    }

    /// Calories and protein to aim for at one meal: what's left today, shared among the meals still to come.
    /// A meal you eat still gets its share when the hall doesn't serve it, or dinner would be planned as the whole day's food.
    static func aim(for meal: String, served: [String], eaten: [Meal], targets: Targets, minuteNow: Int?, plan: FoodPlanSettings = .init()) -> MealAim {
        let done = Set(eaten.compactMap(\.slot))
        func part(_ m: String) -> Double { (weight[m] ?? 0.33) * plan.size(m).share }
        let open = (served + unserved(served, plan: plan)).filter { $0 == meal || (plan.has($0) && !done.contains($0) && isOpen($0, minuteNow)) }
        let share = part(meal) / max(open.reduce(0) { $0 + part($1) }, 0.01)
        let others = eaten.filter { $0.slot != meal }
        // Snacks already eaten come out of what was kept back for them.
        let snacked = others.filter { $0.slot == "Snack" }.reduce(0) { $0 + ($1.calories ?? 0) }
        let calories = Double(targets.calories - max(0, plan.snacks - snacked)) - others.reduce(0) { $0 + Double($1.calories ?? 0) }
        let protein = Double(targets.protein) - others.reduce(0) { $0 + ($1.protein ?? 0) }
        let carbs = Double(targets.carbs) - others.reduce(0) { $0 + (plan.netCarbs ? max(0, ($1.carbs ?? 0) - ($1.fiber ?? 0)) : $1.carbs ?? 0) }
        // Bigger plans and fewer meals need bigger plates than the usual limits.
        let all = plan.eats.reduce(0) { $0 + part($1) }, most = min(1, part(meal) / max(all, 0.25))
        return MealAim(calories: min(max(calories * share, 300), max(950, Double(targets.calories) * most * 1.1)),
                       protein: min(max(protein * share, min(20, Double(targets.protein) * 0.3)), max(65, Double(targets.protein) * most * 0.9)),
                       carbs: max(carbs * share, min(20, Double(targets.carbs) * 0.3), 3),
                       sodium: Double(targets.sodium) * max(most, 1000 / 2300), sugar: targets.sugar.map { max(Double($0) * most, 1) }, size: plan.size(meal))
    }

    static func allowed(_ f: FoodItem, plan: FoodPlanSettings) -> Bool {
        if plan.skipSweets && f.isSweet || !plan.diets.allSatisfy({ $0.allows(f) }) { return false }
        let avoid = plan.avoid
        let text = ([f.name] + f.allergens).joined(separator: " ").lowercased()
        return !avoid.contains { w in let t = w.trimmingCharacters(in: .whitespaces).lowercased(); return !t.isEmpty && text.contains(t) }
    }

    private struct Part { var item: PlateItem, facts: Nutrition, grams: Double, oil: Double, veg: Bool, handheld: Bool, meat: Bool, dairy: Bool
        init(_ f: FoodItem, _ n: Double) { item = .init(food: f, servings: n); facts = f.facts * n; grams = f.bulk * n; oil = f.oil * n; veg = f.role == .vegetable; handheld = f.isHandheld; meat = f.isMeat; dairy = f.contains("milk") }
    }

    /// Lower is better. Zero would be a perfect fit.
    private static func score(_ t: Nutrition, veg: Bool, aim: MealAim, plan: FoodPlanSettings) -> Double {
        let off = (t.calories - aim.calories) / aim.calories
        return abs(off) * (off > 0 ? 4 : 3) + max(0, aim.protein - t.protein) / aim.protein * 5 + max(0, plan.carbs(t) - aim.carbs) / max(aim.carbs, 8) * 2 + (veg ? 0 : 0.7) - min(t.fiber, 12) / 12 * 0.6
            + max(0, t.satFat - 8) / 10 * 0.5 + max(0, t.sodium - aim.sodium) / aim.sodium * (plan.own(.sodium) == nil ? 0.5 : 2) + (aim.sugar.map { max(0, t.sugar - $0) / max($0, 5) } ?? 0)
    }
    private static func cost(_ p: Part?, _ plan: FoodPlanSettings) -> Double {
        p.map { 0.08 + ($0.item.servings > 1 ? 0.06 : 0) + $0.oil * (plan.lessOil ? 0.05 : 0.01) } ?? 0
    }

    /// What it costs to go past a comfortable amount of food.
    private static func stuffed(_ grams: Double, _ size: MealSize) -> Double { max(0, grams - size.grams) / 100 * 1.5 }

    /// Best plates first, each built around a different main dish: a main, sometimes a second serving or a second
    /// protein but never more than two in all, a vegetable and a starch. At most one sandwich, burger or pizza, and no starch beside it.
    static func plates(_ items: [FoodItem], aim: MealAim, plan: FoodPlanSettings = .init(), limit: Int = 6) -> [Plate] {
        var seen = Set<String>()
        let ok = items.filter { allowed($0, plan: plan) && seen.insert($0.name).inserted }
        func pick(_ r: FoodItem.Role, _ n: Int, _ by: (FoodItem) -> Double) -> [FoodItem] { Array(ok.filter { $0.role == r }.sorted { by($0) > by($1) }.prefix(n)) }
        let greasy = plan.lessOil ? 1.0 : 0.2
        var mains = pick(.main, 14) { $0.protein / max($0.calories, 1) - $0.oil * greasy / 200 }
        // Strict diets can leave few or no mains, so the sides with the most protein (beans, tofu, grains) stand in.
        if mains.count < 4 { mains += ok.filter { [.vegetable, .starch].contains($0.role) && $0.protein >= 3 && !$0.isHandheld }.sorted { $0.protein > $1.protein }.prefix(8 - mains.count) }
        let veg = pick(.vegetable, 6) { $0.fiber - $0.calories / 60 - $0.sodium / 500 - $0.oil * greasy / 2 }
        let starch = pick(.starch, 10) { ($0.isHandheld ? -50 : 0) + $0.fiber + $0.protein / 3 - $0.satFat - $0.oil * greasy / 2 }.filter { !$0.isHandheld }
        let vegs: [Part?] = [nil] + veg.flatMap { [Part($0, 1), Part($0, 2)] }
        let starches: [Part?] = [nil] + starch.flatMap { [Part($0, 1), Part($0, 2)] }
        let split = plan.diets.contains(where: \.splitsMeatAndDairy)
        let singles = mains.map { Part($0, 1) }, zero = Nutrition(), size = aim.size

        var best: [(Double, Plate)] = []
        for m in singles {
            var top = Double.infinity, parts: [Part] = []
            let firsts = m.handheld || size.entrees < 2 ? [m] : [m, Part(m.item.food, 2)]
            let seconds: [Part?] = [nil] + singles.filter { $0.item.id != m.item.id && !($0.handheld || m.handheld) }
            for a in firsts { for b in seconds {
                let entrees = a.item.servings + (b == nil ? 0 : 1)
                if entrees > size.entrees { continue }
                let ab = a.facts + (b?.facts ?? zero), abGrams = a.grams + (b?.grams ?? 0), abCost = cost(a, plan) + cost(b, plan) + (b == nil ? 0 : 0.35)
                for v in vegs where v == nil || v?.item.id != a.item.id && v?.item.id != b?.item.id {
                    let abv = ab + (v?.facts ?? zero), c0 = abCost + cost(v, plan), n = entrees + (v?.item.servings ?? 0), g = abGrams + (v?.grams ?? 0)
                    if n > size.servings || v != nil && g > size.grams * 1.25 { continue }
                    for c in starches where c == nil || !a.handheld && c?.item.id != a.item.id && c?.item.id != b?.item.id {
                        if let c, n + c.item.servings > size.servings || g + c.grams > size.grams * 1.25 { continue }
                        if split, [a, b, v, c].contains(where: { $0?.meat == true }), [a, b, v, c].contains(where: { $0?.dairy == true }) { continue }
                        let x = score(abv + (c?.facts ?? zero), veg: v != nil || a.veg || b?.veg == true, aim: aim, plan: plan) + c0 + cost(c, plan) + stuffed(g + (c?.grams ?? 0), size)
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
        score(p.total, veg: p.items.contains { $0.food.role == .vegetable }, aim: aim, plan: plan) + p.items.reduce(0) { $0 + cost(Part($1.food, $1.servings), plan) } + stuffed(p.items.reduce(0) { $0 + $1.food.bulk * $1.servings }, aim.size)
    }
}

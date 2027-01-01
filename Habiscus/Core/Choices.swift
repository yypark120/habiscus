import Foundation

/// A way of eating that rules dishes out. Any number can be on at once.
/// Michigan Dining labels dishes vegan, vegetarian, gluten free, halal and kosher, and lists allergens.
/// Everything else here is worked out from those and from the dish's name.
enum Diet: String, Codable, CaseIterable, Identifiable {
    case vegetarian, vegan, pescatarian, halal, kosher, kosherStyle, noPork, noBeef, glutenFree, dairyFree, eggFree, nutFree, soyFree, noSeafood, paleo
    var id: String { rawValue }
    var label: String {
        switch self {
        case .vegetarian: "Vegetarian"
        case .vegan: "Vegan"
        case .pescatarian: "Pescatarian"
        case .halal: "Halal"
        case .kosher: "Kosher"
        case .kosherStyle: "Kosher style"
        case .noPork: "No pork"
        case .noBeef: "No beef"
        case .glutenFree: "Gluten free"
        case .dairyFree: "Dairy free"
        case .eggFree: "Egg free"
        case .nutFree: "Nut free"
        case .soyFree: "Soy free"
        case .noSeafood: "No seafood"
        case .paleo: "Paleo"
        }
    }
    /// What it does, where the name alone doesn't say.
    var detail: String? {
        switch self {
        case .pescatarian: "Vegetarian dishes and fish"
        case .halal: "Dishes labeled halal, and vegetarian ones. No pork or alcohol"
        case .kosher: "Only dishes labeled kosher. Most days that's a few"
        case .kosherStyle: "No pork or shellfish, and no meat with dairy. Not certified"
        case .glutenFree: "Only dishes labeled gluten free"
        case .paleo: "No grains, dairy, beans or soy"
        default: nil
        }
    }
    /// Meat and dairy can't share a plate.
    var splitsMeatAndDairy: Bool { self == .kosher || self == .kosherStyle }

    func allows(_ f: FoodItem) -> Bool {
        let meatless = f.has("Vegan") || f.has("Vegetarian"), seafood = f.contains("fish", "shellfish")
        return switch self {
        case .vegetarian: meatless
        case .vegan: f.has("Vegan")
        case .pescatarian: meatless || (seafood && !f.isMeat)
        case .halal: (f.has("Halal") || meatless) && !f.contains("pork", "alcohol")
        case .kosher: f.has("Kosher")
        case .kosherStyle: !f.contains("pork", "shellfish") && !f.says(["bacon", "ham ", "pepperoni", "prawn", "shrimp", "crab", "lobster", "clam"]) && !(f.isMeat && f.contains("milk"))
        case .noPork: !f.contains("pork") && !f.says(["pork", "pepperoni", "ham "])
        case .noBeef: !f.contains("beef") && !f.says(["beef"])
        case .glutenFree: f.has("Gluten Free")
        case .dairyFree: !f.contains("milk")
        case .eggFree: !f.contains("eggs")
        case .nutFree: !f.contains("peanuts", "tree nuts")
        case .soyFree: !f.contains("soy")
        case .noSeafood: !seafood
        case .paleo: !f.contains("wheat", "oats", "milk", "soy", "peanuts") && !f.says(["rice", "bean", "lentil", "chickpea", "hummus", "quinoa", "corn", "tofu", "polenta", "grits", "couscous", "barley", "arroz", "peas ", "pea ", "pasta", "pita", "bread"])
        }
    }
}

extension FoodItem {
    func has(_ trait: String) -> Bool { traits.contains { $0.caseInsensitiveCompare(trait) == .orderedSame } }
    /// Whether any listed allergen matches. "fish" doesn't match "shellfish".
    func contains(_ words: String...) -> Bool {
        allergens.contains { a in
            let parts = a.lowercased().split(separator: "/").map { $0.trimmingCharacters(in: .whitespaces) }
            return parts.contains { p in words.contains(p) }
        }
    }
    func says(_ words: [String]) -> Bool { let n = name.lowercased() + " "; return words.contains { n.contains($0) } }
    var isMeat: Bool {
        if has("Vegan") || has("Vegetarian") { return false }
        return contains("beef", "pork") || says(["beef", "pork", "chicken", "turkey", "lamb", "brisket", "burger", "bacon", "ham ", "sausage", "meat", "pepperoni", "duck", "steak", "pollo", "chuck", "kofta", "gyro"])
    }
}

/// How the day's calories split up. Protein comes first, this sets the carbs, and fat is the rest.
enum EatingStyle: String, Codable, CaseIterable, Identifiable {
    case highCarb, balanced, lower, low, keto, own
    var id: String { rawValue }
    var share: Double? {
        switch self { case .highCarb: 0.55; case .balanced: 0.45; case .lower: 0.35; case .low: 0.25; case .keto: 0.05; case .own: nil }
    }
    var label: String {
        switch self {
        case .highCarb: "High carb"
        case .balanced: "Balanced"
        case .lower: "Lower carb"
        case .low: "Low carb"
        case .keto: "Keto"
        case .own: "My own"
        }
    }
}

enum Nutrient: String, Codable, CaseIterable, Identifiable {
    case calories, protein, carbs, fat, fiber, sugar, sodium
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var unit: String { self == .calories ? "cal" : self == .sodium ? "mg" : "g" }
    /// A ceiling, not something to reach.
    var isLimit: Bool { [.carbs, .sugar, .sodium].contains(self) }
    func amount(_ n: Nutrition) -> Double {
        switch self {
        case .calories: n.calories
        case .protein: n.protein
        case .carbs: n.carbs
        case .fat: n.fat
        case .fiber: n.fiber
        case .sugar: n.sugar
        case .sodium: n.sodium
        }
    }
    func amount(_ m: Meal) -> Double? {
        switch self {
        case .calories: m.calories.map(Double.init)
        case .protein: m.protein
        case .carbs: m.carbs
        case .fat: m.fat
        case .fiber: m.fiber
        case .sugar: m.sugar
        case .sodium: m.sodium
        }
    }
}

/// Weight is stored in pounds and height in inches. This is how they're shown and typed.
enum BodyUnit: String, Codable, CaseIterable, Identifiable {
    case lb, kg
    var id: String { rawValue }
    var label: String { self == .lb ? "Pounds and feet" : "Kilograms and centimeters" }
    func shown(_ lb: Double) -> Double { self == .lb ? lb : lb * 0.45359237 }
    func stored(_ shown: Double) -> Double { self == .lb ? shown : shown / 0.45359237 }
    func number(_ lb: Double) -> String { shown(lb).formatted(.number.precision(.fractionLength(0...1))) }
    func text(_ lb: Double) -> String { "\(number(lb)) \(rawValue)" }
    func height(_ inches: Double) -> String {
        if self == .kg { return "\(Int((inches * 2.54).rounded())) cm" }
        return "\(Int(inches) / 12) ft \(inches.truncatingRemainder(dividingBy: 12).formatted(.number.precision(.fractionLength(0...1)))) in"
    }
}

/// The cards on Today, in the order you want them.
enum TodayCard: String, Codable, CaseIterable, Identifiable {
    case tools, water, workouts, food, habits, mood
    var id: String { rawValue }
    var label: String { self == .tools ? "Quick tools" : rawValue.capitalized }
    /// The tasks logged on this card. While one is part of a full day, the card stays.
    var tasks: [TaskKind] {
        switch self {
        case .water: [.water]
        case .workouts: [.main, .outdoor]
        case .food: [.diet]
        case .tools: QuickTool.allCases.compactMap(\.task)
        case .habits, .mood: []
        }
    }
}

/// The icons in the Quick tools card.
enum QuickTool: String, Codable, CaseIterable, Identifiable {
    case photo, outfit, reading, weight
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var task: TaskKind? { switch self { case .photo: .photo; case .reading: .reading; case .outfit, .weight: nil } }
}

enum Look: String, Codable, CaseIterable, Identifiable {
    case sun, phone, light, dark
    var id: String { rawValue }
    var label: String { switch self { case .sun: "Time of day"; case .phone: "iPhone setting"; case .light: "Light"; case .dark: "Dark" } }
}

/// What the outdoor workout starts as. Swapping still offers the others.
enum OutdoorKind: String, Codable, CaseIterable, Identifiable {
    case run, walk, ride, routine
    var id: String { rawValue }
}

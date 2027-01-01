import XCTest
@testable import HabiscusCore

/// Uses the real menus for January 13, 2027, saved from dining.umich.edu.
final class DiningTests: XCTestCase {
    static let menus = try! HallMenu.parse(String(contentsOf: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixtures/menus-2027-01-13.json"), encoding: .utf8))
    let targets = Targets(weightLb: 180, heightIn: 68, plan: .init(deficit: 500))

    func testTargetsMatchHandCalculation() {
        // 81.65 kg, 172.72 cm. Lean: 0.3295 × 81.65 + 0.37 × 172.72 − 33.75 = 57.06 kg.
        // 370 + 21.6 × 57.06 = 1602; × 1.5 = 2404; − 500 = 1904.
        XCTAssertEqual(targets.resting, 1600); XCTAssertEqual(targets.burn, 2400); XCTAssertEqual(targets.calories, 1900)
        XCTAssertEqual(targets.protein, 165); XCTAssertEqual(targets.carbs, 165); XCTAssertEqual(targets.fat, 64); XCTAssertEqual(targets.fiber, 30); XCTAssertEqual(targets.poundsPerWeek, 1.0, accuracy: 0.01); XCTAssertFalse(targets.floored)
    }
    func testNoCutUnlessChosen() {
        let t = Targets(weightLb: 130, heightIn: 65, plan: .init())
        XCTAssertEqual(t.calories, t.burn); XCTAssertFalse(t.floored)
    }
    func testNeverBelowRestingBurn() {
        let t = Targets(weightLb: 130, heightIn: 65, plan: .init(activity: 1.35, deficit: 750))
        XCTAssertTrue(t.floored); XCTAssertEqual(t.calories, t.resting)
    }
    func testNoCutWhenAlreadyLight() {
        let t = Targets(weightLb: 125, heightIn: 68, plan: .init(deficit: 500))   // BMI 19.0
        XCTAssertTrue(t.holding); XCTAssertEqual(t.calories, t.burn)
        XCTAssertFalse(Targets(weightLb: 140, heightIn: 68, plan: .init()).holding)   // BMI 21.3
    }
    func testEveryHallParsed() {
        XCTAssertEqual(Set(Self.menus.compactMap(\.hall)), Set(DiningHall.allCases))
        let eggs = Self.menus[0].meals![0].items.first { $0.name == "Scrambled Eggs" }!
        XCTAssertEqual([eggs.calories, eggs.protein, eggs.fat, eggs.sodium, eggs.grams], [163, 11, 12, 116, 84])
    }
    func testAimSharesOutWhatIsLeft() {
        let served = ["Breakfast", "Lunch", "Dinner"]
        XCTAssertEqual(MealPlanner.aim(for: "Lunch", served: served, eaten: [], targets: targets, minuteNow: nil).calories, 1900 * 0.35, accuracy: 1)
        let ate = [Meal(name: "x", calories: 500, protein: 30, slot: "Breakfast")]
        XCTAssertEqual(MealPlanner.aim(for: "Lunch", served: served, eaten: ate, targets: targets, minuteNow: 720).calories, 1400 * 0.35 / 0.75, accuracy: 1)
    }
    func testDinnerIsNotTheWholeDayWhenOnlyDinnerIsServed() {
        var big = targets; big.calories = 2200
        func dinner(_ served: [String], _ now: Int? = nil) -> Double { MealPlanner.aim(for: "Dinner", served: served, eaten: [], targets: big, minuteNow: now).calories }
        XCTAssertEqual(dinner(["Dinner"]), 2200 * 0.40, accuracy: 1)
        XCTAssertEqual(dinner(["Brunch", "Dinner"]), 2200 * 0.44, accuracy: 1, "no more than a big plate")
        XCTAssertEqual(dinner(["Lunch", "Dinner"], 960), dinner(["Dinner"], 960), accuracy: 1)
    }
    func testMealsTheHallDoesNotServeAreStillShown() {
        XCTAssertEqual(MealPlanner.meals(["Dinner"], plan: .init()), ["Breakfast", "Lunch", "Dinner"])
        XCTAssertEqual(MealPlanner.meals(["Brunch", "Dinner"], plan: .init()), ["Brunch", "Dinner"])
        XCTAssertEqual(MealPlanner.meals(["Dinner"], plan: .init(eats: ["Lunch", "Dinner"])), ["Lunch", "Dinner"])
        XCTAssertEqual(MealPlanner.unserved(["Breakfast", "Lunch", "Dinner"], plan: .init()), [])
    }
    func testNextMeal() {
        let all = ["Breakfast", "Lunch", "Dinner"], lunch = [Meal(name: "x", slot: "Lunch")]
        XCTAssertEqual(MealPlanner.next(served: all, eaten: [], minuteNow: 480), "Breakfast")
        XCTAssertEqual(MealPlanner.next(served: all, eaten: [], minuteNow: 700), "Lunch")
        XCTAssertEqual(MealPlanner.next(served: all, eaten: lunch, minuteNow: 700), "Dinner")
        XCTAssertEqual(MealPlanner.next(served: ["Brunch", "Dinner"], eaten: lunch, minuteNow: 700), "Dinner")
        XCTAssertEqual(MealPlanner.next(served: all, eaten: [], minuteNow: 480, plan: .init(eats: ["Lunch", "Dinner"])), "Lunch")
        XCTAssertNil(MealPlanner.next(served: all, eaten: [], minuteNow: 1300)); XCTAssertNil(MealPlanner.next(served: [], eaten: [], minuteNow: 480))
    }
    func testPortions() {
        func p(_ s: String, _ n: Double = 1) -> String { var f = Self.menus[0].meals![0].items[0]; f.serving = s; return f.portion(n) }
        XCTAssertEqual([p("3 oz Serving (91g)"), p("3 oz Serving (91g)", 1.5), p("1/2 Cup (113g)"), p("1/2 Cup (113g)", 2), p("1/2 cup Serving (84g)", 3)], ["3 oz", "4½ oz", "½ cup", "1 cup", "1½ cups"])
        XCTAssertEqual([p("Slice (113g)"), p("Slice (113g)", 2), p("Sandwich (145g)", 2), p("Patty (43g)", 2), p("Pieces (89g)", 2), p("1/2 Serving (43g)"), p("Ounce (28g)", 2)], ["1 slice", "2 slices", "2 sandwiches", "2 patties", "178 g", "43 g", "2 oz"])
        for hall in Self.menus { for m in hall.meals! { for f in m.items where f.hasFacts { XCTAssertFalse(f.portion().trimmingCharacters(in: .whitespaces).isEmpty, f.name) } } }
    }
    func testEatingOutShrinksTheNextMeal() {
        let out = [Meal(name: "Burger and fries", calories: 1400, slot: "Lunch", place: "Somewhere", rough: true)]
        let dinner = MealPlanner.aim(for: "Dinner", served: ["Breakfast", "Lunch", "Dinner"], eaten: out, targets: targets, minuteNow: 1020)
        XCTAssertEqual(dinner.calories, 500, accuracy: 1); XCTAssertEqual(dinner.protein, 65)
    }
    func testAvoidedFoodNeverSuggested() {
        for hall in Self.menus { for meal in hall.meals! {
            for p in MealPlanner.plates(meal.items, aim: .init(calories: 700, protein: 45, carbs: 60), plan: .init(avoid: ["pork", "milk"])) {
                for i in p.items { XCTAssertFalse(i.food.allergens.contains("pork") || i.food.allergens.contains("milk"), i.food.name) }
            }
        } }
    }
    func testSuggestionsAreSensible() {
        for hall in Self.menus {
            var day = Nutrition()
            for meal in hall.meals! {
                let aim = MealPlanner.aim(for: meal.name, served: hall.meals!.map(\.name), eaten: [], targets: targets, minuteNow: nil)
                let p = MealPlanner.plates(meal.items, aim: aim)
                XCTAssertFalse(p.isEmpty, "\(hall.slug) \(meal.name)")
                XCTAssertLessThanOrEqual(p[0].items.filter(\.food.isHandheld).reduce(0) { $0 + $1.servings }, 1, p[0].title)
                for i in p.flatMap(\.items) { XCTAssertFalse(i.food.isSweet, i.food.name) }
                let t = p[0].total; day = day + t
                // A plate you could eat comes first, so it can land well under the goal, but not over it.
                XCTAssertLessThan(t.calories / aim.calories, 1.15, p[0].title); XCTAssertGreaterThan(t.calories / aim.calories, 0.55, "\(hall.slug) \(meal.name) \(p[0].title)")
                print("\(hall.slug) \(meal.name) aim \(Int(aim.calories))/\(Int(aim.protein)): \(p[0].title) = \(Int(t.calories)) cal, \(Int(t.protein)) g, C \(Int(t.carbs))/\(Int(aim.carbs)), sugar \(Int(t.sugar)), oil ~\(Int(p[0].items.reduce(0) { $0 + $1.food.oil * $1.servings })), Na \(Int(t.sodium))")
            }
            print("   day \(Int(day.calories)) cal, \(Int(day.protein)) g protein, \(Int(day.carbs)) g carbs, \(Int(day.fat)) g fat, \(Int(day.sugar)) g sugar, \(Int(day.fiber)) g fiber")
        }
    }
    /// One or two entrees, and an amount of food a person would eat, whatever the calorie goal.
    func testPlatesAreAMealYouCouldEat() {
        let big = Targets(weightLb: 200, heightIn: 70, plan: .init(deficit: 300))
        for size in MealSize.allCases { for hall in Self.menus { for meal in hall.meals! {
            let plan = FoodPlanSettings(sizes: [meal.name: size])
            let aim = MealPlanner.aim(for: meal.name, served: hall.meals!.map(\.name), eaten: [], targets: big, minuteNow: nil, plan: plan)
            XCTAssertEqual(aim.size, size)
            let plates = MealPlanner.plates(meal.items, aim: aim, plan: plan)
            XCTAssertFalse(plates.isEmpty)
            for p in plates {
                XCTAssertLessThanOrEqual(p.items.filter { $0.food.role == .main }.reduce(0) { $0 + $1.servings }, size == .lighter ? 1 : 2, p.title)
                XCTAssertLessThanOrEqual(p.items.reduce(0) { $0 + $1.servings }, size.servings, p.title)
                XCTAssertLessThan(p.items.reduce(0) { $0 + $1.food.bulk * $1.servings }, size.grams * 1.25, p.title)
            }
            if hall.slug == "mosher-jordan" || hall.slug == "south-quad" { print("SIZE \(hall.slug) \(meal.name) \(size) aim \(Int(aim.calories))/\(Int(aim.protein)): \(plates[0].title) = \(Int(plates[0].total.calories)) cal, \(Int(plates[0].total.protein)) g, \(Int(plates[0].items.reduce(0) { $0 + $1.food.bulk * $1.servings })) g food") }
        } } }
    }
    func testLighterDinnerMovesCaloriesToOtherMeals() {
        let served = ["Breakfast", "Lunch", "Dinner"], plan = FoodPlanSettings(sizes: ["Dinner": .lighter])
        func aim(_ m: String, _ p: FoodPlanSettings) -> Double { MealPlanner.aim(for: m, served: served, eaten: [], targets: targets, minuteNow: nil, plan: p).calories }
        XCTAssertLessThan(aim("Dinner", plan), aim("Dinner", .init())); XCTAssertGreaterThan(aim("Lunch", plan), aim("Lunch", .init()))
        XCTAssertEqual(served.reduce(0) { $0 + aim($1, plan) }, 1900, accuracy: 2)
    }
    func testPlanningIsQuick() {
        let m = Self.menus.flatMap { $0.meals! }.max { $0.items.count < $1.items.count }!, start = Date()
        _ = MealPlanner.plates(m.items, aim: .init(calories: 700, protein: 45, carbs: 60))
        print("PLAN \(m.items.count) dishes \(Int(Date().timeIntervalSince(start) * 1000)) ms")
    }
}

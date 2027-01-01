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
                XCTAssertLessThan(abs(t.calories - aim.calories) / aim.calories, 0.3, "\(hall.slug) \(meal.name) \(p[0].title)")
                print("\(hall.slug) \(meal.name) aim \(Int(aim.calories))/\(Int(aim.protein)): \(p[0].title) = \(Int(t.calories)) cal, \(Int(t.protein)) g, C \(Int(t.carbs))/\(Int(aim.carbs)), sugar \(Int(t.sugar)), oil ~\(Int(p[0].items.reduce(0) { $0 + $1.food.oil * $1.servings })), Na \(Int(t.sodium))")
            }
            print("   day \(Int(day.calories)) cal, \(Int(day.protein)) g protein, \(Int(day.carbs)) g carbs, \(Int(day.fat)) g fat, \(Int(day.sugar)) g sugar, \(Int(day.fiber)) g fiber")
        }
    }
}

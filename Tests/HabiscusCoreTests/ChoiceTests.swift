import XCTest
@testable import HabiscusCore

final class ChoiceTests: XCTestCase {
    private func dishes() -> [FoodItem] { DiningTests.menus.flatMap { $0.meals! }.flatMap(\.items) }
    private func plan(_ change: (inout FoodPlanSettings) -> Void) -> FoodPlanSettings { var p = FoodPlanSettings(); change(&p); return p }
    private func targets(_ p: FoodPlanSettings, lb: Double = 180) -> Targets { Targets(weightLb: lb, heightIn: 68, plan: p) }

    // MARK: Food

    func testSurplus() {
        let t = targets(plan { $0.deficit = -300 })   // burn 2404, see DiningTests
        XCTAssertEqual(t.calories, 2700); XCTAssertEqual(t.poundsPerWeek, -0.6, accuracy: 0.01)
        XCTAssertEqual(Targets(weightLb: 125, heightIn: 68, plan: plan { $0.deficit = -300 }).poundsPerWeek, -0.6, accuracy: 0.05)   // low BMI can still gain
    }
    func testOwnNumbersWin() {
        let t = targets(plan { $0.own = ["calories": 2000, "protein": 120, "fat": 80, "fiber": 25, "sugar": 40, "sodium": 1500] })
        XCTAssertEqual([t.calories, t.protein, t.fat, t.fiber, t.sodium, t.sugar], [2000, 120, 80, 25, 1500, 40])
        XCTAssertEqual(t.carbs, 175)   // 35% of 2000 is 175 g, and 200 g would fit
        XCTAssertEqual(targets(plan { $0.own = ["calories": 2000, "protein": 150, "fat": 120] }).carbs, 80)   // (2000 − 600 − 1080) / 4
    }
    func testOwnCaloriesKeepTheFloors() {
        let low = targets(plan { $0.own = ["calories": 900] })
        XCTAssertTrue(low.floored); XCTAssertEqual(low.calories, low.resting)
        let light = Targets(weightLb: 125, heightIn: 68, plan: plan { $0.own = ["calories": 1500] })   // BMI 19
        XCTAssertEqual(light.calories, light.burn)
    }
    func testKeto() {
        var p = plan { $0.carbShare = EatingStyle.keto.share!; $0.netCarbs = true }
        XCTAssertEqual(p.style, .keto); XCTAssertEqual(targets(p).carbs, 30)   // 5% of 2400 cal
        XCTAssertEqual(p.carbs(.init(carbs: 20, fiber: 8)), 12)
        XCTAssertEqual(FoodPlanSettings().style, .lower)
        p.own["carbs"] = 40; XCTAssertEqual(p.style, .own); XCTAssertEqual(targets(p).carbs, 40)
        var keto = 0.0, usual = 0.0
        for hall in DiningTests.menus { for m in hall.meals! {
            func best(_ p: FoodPlanSettings) -> Nutrition {
                MealPlanner.plates(m.items, aim: MealPlanner.aim(for: m.name, served: hall.meals!.map(\.name), eaten: [], targets: targets(p), minuteNow: nil, plan: p), plan: p).first?.total ?? .init()
            }
            p.own = [:]; keto += p.carbs(best(p)); usual += best(.init()).carbs
        } }
        XCTAssertLessThan(keto, usual / 2)
    }
    func testDietsFilterRealMenus() {
        let all = dishes()
        func names(_ d: Diet) -> [FoodItem] { all.filter { d.allows($0) } }
        for d in Diet.allCases { XCTAssertFalse(names(d).isEmpty, d.label); print(d.label, names(d).count, "of", all.count) }
        XCTAssertTrue(names(.vegan).allSatisfy { Diet.vegetarian.allows($0) })
        for d in [Diet.vegan, .vegetarian] { XCTAssertFalse(names(d).contains { $0.allergens.contains("beef") || $0.allergens.contains("pork") || $0.allergens.contains("fish") }, d.label) }
        XCTAssertFalse(names(.vegan).contains { $0.allergens.contains("milk") || $0.allergens.contains("eggs") })
        XCTAssertFalse(names(.halal).contains { $0.allergens.contains("pork") || $0.allergens.contains("alcohol") })
        XCTAssertTrue(names(.kosher).allSatisfy { $0.traits.contains("Kosher") })
        XCTAssertFalse(names(.glutenFree).contains { $0.allergens.contains("wheat/barley/rye") }, "labeled gluten free but lists wheat")
        XCTAssertFalse(names(.pescatarian).contains { $0.name.contains("Chicken") })
        XCTAssertFalse(names(.paleo).contains { $0.name.contains("Arroz") || $0.name.contains("Peas") })
        XCTAssertFalse(names(.nutFree).contains { $0.allergens.contains("tree nuts") })
    }
    func testKosherStyleSplitsMeatAndDairy() {
        let p = plan { $0.diets = [.kosherStyle] }
        for hall in DiningTests.menus { for m in hall.meals! { for plate in MealPlanner.plates(m.items, aim: .init(calories: 700, protein: 45, carbs: 60), plan: p) {
            XCTAssertFalse(plate.items.contains { $0.food.isMeat } && plate.items.contains { $0.food.contains("milk") }, plate.title)
        } } }
    }
    func testFewerMealsGetBiggerPlates() {
        let p = plan { $0.eats = ["Lunch", "Dinner"] }, t = targets(p), served = ["Breakfast", "Lunch", "Dinner"]
        let sum = ["Lunch", "Dinner"].map { MealPlanner.aim(for: $0, served: served, eaten: [], targets: t, minuteNow: nil, plan: p).calories }.reduce(0, +)
        XCTAssertEqual(sum, Double(t.calories), accuracy: 2)
    }
    func testSnacksAreKeptBack() {
        let p = plan { $0.snacks = 300 }, t = targets(p), served = ["Breakfast", "Lunch", "Dinner"]
        func lunch(_ ate: [Meal]) -> Double { MealPlanner.aim(for: "Lunch", served: served, eaten: ate, targets: t, minuteNow: nil, plan: p).calories }
        XCTAssertEqual(lunch([]), 2100 * 0.35, accuracy: 2)
        XCTAssertEqual(lunch([Meal(name: "Bar", calories: 300, slot: "Snack")]), lunch([]), accuracy: 2)
    }
    func testFoodTextShowsOnlyWhatIsTracked() {
        let n = Nutrition(calories: 520, protein: 38, carbs: 40, fat: 12, fiber: 9)
        XCTAssertEqual(plan { $0.track = [.protein, .carbs]; $0.netCarbs = true }.text(n), "38 g protein · 31 g net carbs")
        XCTAssertEqual(plan { $0.track = [] }.text(n), "")
    }

    // MARK: Everything else

    func testSeparateWorkoutLengthsAndReadingMinutes() {
        var g = Goals(); g.minutes = 60; g.outdoorMinutes = 20; g.readMinutes = 30
        var d = DayLog(key: "2027-01-01", goals: g)
        d.main.minutes = 45; d.outdoor.minutes = 20; d.reading = [.init(bookID: UUID(), pages: 0, minutes: 30)]
        XCTAssertFalse(d.isDone(.main)); XCTAssertTrue(d.isDone(.outdoor)); XCTAssertTrue(d.isDone(.reading))
    }
    func testOutdoorStartFillsTheGoal() {
        for k in [OutdoorKind.run, .ride, .walk] { for goal in [20, 30, 45, 60] {
            let p = WorkoutPicker.outdoorStart(k, active: min(30, goal), goal: goal, morning: false)
            XCTAssertEqual(p.exercises.reduce(0) { $0 + Int($1.detail.prefix { $0.isNumber })! }, goal, "\(k) \(goal)")
        } }
        for p in WorkoutPicker.outdoorPlans { XCTAssertEqual(WorkoutPicker.fit(p, to: 60).exercises.reduce(0) { $0 + Int($1.detail.prefix { $0.isNumber })! }, 60) }
        XCTAssertEqual(AppSettings().outdoorStart?.title, "Morning run")
    }
    func testSkippedKindsAndExercisesNeverPicked() {
        let strength: [Focus] = [.fullBody, .push, .pull, .legs]
        for v in 0..<12 {
            XCTAssertFalse(strength.contains(WorkoutPicker.main(history: [], variant: v, equipment: .gym, skip: strength).focus))
            XCTAssertFalse(WorkoutPicker.main(history: [], variant: v, equipment: .gym, avoid: ["squat", "press"]).exercises.contains { $0.name.lowercased().contains("squat") || $0.name.lowercased().contains("press") })
        }
        let legs = WorkoutPicker.main(history: [.init(daysAgo: 1, plan: .init(title: "", focus: .legs, exercises: []))], variant: 0, equipment: .gym, skip: WorkoutPicker.choices.filter { $0 != .legs })
        XCTAssertEqual(legs.focus, .legs)
    }
    func testReminderDaysAndMessage() {
        var s = AppSettings(); s.starts = ["2027-01-01"]; s.goals.habits = []
        s.reminders = [.init(kind: .weighIn, times: [480], days: [2], message: "Step on")]   // Mondays
        let p = ReminderPlanner.plan(settings: s, days: [:], now: Day.at(minutes: 0, on: "2027-01-01")).filter { $0.kind == .weighIn }
        XCTAssertEqual(p.map { Day.key(for: $0.date) }, ["2027-01-04", "2027-01-11"]); XCTAssertEqual(p.first?.body, "Step on")
    }
    func testBodyUnits() {
        XCTAssertEqual(BodyUnit.kg.text(220.462), "100 kg"); XCTAssertEqual(BodyUnit.kg.stored(100), 220.462, accuracy: 0.001)
        XCTAssertEqual([BodyUnit.lb, .kg].map { $0.height(65) }, ["5 ft 5 in", "165 cm"])
    }
    func testCardsATaskNeedsStayVisible() {
        var s = AppSettings(); s.cards = [.mood]; s.goals.tasks = [.water]
        XCTAssertEqual(s.shownCards, [.mood, .water])
    }
    /// Photos, reading and weight were cards before they were icons in Quick tools.
    func testOldCardsFoldIntoQuickTools() throws {
        func open(_ cards: String) throws -> AppSettings { try Tolerant.decode(Data("{\"outfitPhotos\":true,\"cards\":[\(cards)]}".utf8), over: AppSettings()) }
        let standard = try open(#""water","workouts","food","photos","reading","habits","mood","weight""#)
        XCTAssertEqual(standard.shownCards, [.tools, .water, .workouts, .food, .habits, .mood]); XCTAssertEqual(standard.shownTools, [.photo, .outfit, .reading, .weight])
        let own = try open(#""mood","reading","water","photos","food","workouts""#)
        XCTAssertEqual(own.shownCards, [.mood, .tools, .water, .food, .workouts]); XCTAssertEqual(own.shownTools, [.reading, .photo, .outfit])
        XCTAssertFalse(own.isShown(QuickTool.weight)); XCTAssertEqual(try Tolerant.decode(Tolerant.encode(own), over: AppSettings()), own)
        XCTAssertEqual(try open(#""mood""#).shownTools, [.photo, .reading], "needed by their tasks")
    }
    func testQuickToolsHideAndShow() {
        var s = AppSettings(); s.goals.tasks = [.water]
        XCTAssertEqual(s.shownTools, [.photo, .reading, .weight])
        for t in s.shownTools { s.hide(t) }
        XCTAssertFalse(s.shownCards.contains(.tools)); XCTAssertFalse(s.isShown(QuickTool.weight))
        s.show(TodayCard.tools); XCTAssertEqual(s.shownCards.last, .tools); XCTAssertEqual(s.shownTools, [.photo, .reading, .weight])
        s.show(QuickTool.outfit); XCTAssertTrue(s.outfitPhotos); XCTAssertEqual(s.shownTools.last, .outfit)
        s.hide(QuickTool.outfit); XCTAssertFalse(s.outfitPhotos)
        s.hide(TodayCard.tools); XCTAssertFalse(s.isShown(QuickTool.weight))
        s.goals.tasks = [.reading]; XCTAssertTrue(s.shownCards.contains(.tools))
    }
    /// A settings file from before these choices existed keeps what it had and gets the defaults for the rest.
    func testOldSettingsStillOpen() throws {
        let old = #"{"onboarded":true,"followsSun":false,"morningRun":false,"food":{"deficit":500,"carbShare":0.25,"hall":"bursley","activity":1.5,"avoid":["pork"],"skipSweets":false,"lessOil":true},"reminders":[{"kind":"weighIn","on":true,"times":[465]}]}"#
        let s = try Tolerant.decode(Data(old.utf8), over: AppSettings())
        XCTAssertEqual(s.appearance, .phone); XCTAssertNil(s.outdoorStart); XCTAssertEqual(s.food.deficit, 500); XCTAssertEqual(s.food.style, .low)
        XCTAssertEqual(s.food.track, [.calories, .protein, .carbs, .fiber]); XCTAssertEqual(s.cards, TodayCard.allCases); XCTAssertNil(s.reminders[0].days); XCTAssertNil(s.goals.readMinutes); XCTAssertEqual(s.goals.readBy, .pages); XCTAssertEqual(s.food.size("Dinner"), .normal)
        XCTAssertEqual(try Tolerant.decode(Tolerant.encode(s), over: AppSettings()), s)
    }

    /// The old gallon default drops to the new one before the challenge starts, and never during it.
    func testOldGallonGoalIsLowered() {
        var s = AppSettings(); s.onboarded = true; s.starts = ["2027-01-01"]; s.goals.waterOz = 128; s.morningRun = false; s.outdoorKind = .routine
        var under = s; under.modernize(today: "2027-01-05"); XCTAssertEqual(under.goals.waterOz, 128)
        s.modernize(today: "2026-12-31"); XCTAssertEqual(s.goals.waterOz, 64); XCTAssertEqual(s.outdoorKind, .run); XCTAssertNotNil(s.outdoorStart)
        s.goals.waterOz = 100; s.modernize(today: "2026-12-31"); XCTAssertEqual(s.goals.waterOz, 100)
    }
    func testOutfitReminderNeedsOutfitPhotos() {
        var s = AppSettings(); s.starts = ["2027-01-01"]; s.reminders = [.init(kind: .outfitPhoto, times: [570])]
        let now = Day.at(minutes: 480, on: "2027-01-02")
        XCTAssertFalse(ReminderPlanner.plan(settings: s, days: [:], now: now).contains { $0.id.contains("outfit") })
        s.outfitPhotos = true
        XCTAssertTrue(ReminderPlanner.plan(settings: s, days: [:], now: now).contains { $0.id.contains("outfit") })
    }

    /// Every diet should get a plate at lunch and dinner from a real menu, even with no labeled mains.
    /// Kosher and paleo are left out: some halls have nothing that fits.
    func testDietsStillGetPlates() {
        var missing: [String] = []
        for d in Diet.allCases where ![.kosher, .paleo].contains(d) {
            var plan = FoodPlanSettings(); plan.diets = [d]
            let t = Targets(weightLb: 130, heightIn: 65, plan: plan)
            for hall in DiningTests.menus { for m in hall.meals! where ["Lunch", "Dinner"].contains(m.name) {
                let items = m.items
                let p = MealPlanner.plates(items, aim: MealPlanner.aim(for: m.name, served: ["Breakfast", "Lunch", "Dinner"], eaten: [], targets: t, minuteNow: nil, plan: plan), plan: plan)
                if p.isEmpty { missing.append("\(d) \(hall.slug) \(m.name)") }
                XCTAssertTrue(p.allSatisfy { Set($0.items.map(\.id)).count == $0.items.count })
            } }
        }
        XCTAssertEqual(missing, [])
    }

    func testReadingByChapter() {
        var d = DayLog(key: "2027-01-02", goals: Goals()); d.goals.readBy = .chapters
        XCTAssertEqual(d.goals.readGoal, 1); XCTAssertEqual(d.goals.readUnit, "chapter"); XCTAssertNil(d.goals.readMinutes)
        d.reading = [.init(bookID: UUID(), pages: 30)]; XCTAssertFalse(d.isDone(.reading))
        d.reading.append(.init(bookID: UUID(), pages: 0, chapters: 1)); XCTAssertTrue(d.isDone(.reading)); XCTAssertEqual(d.pagesTotal, 30)
        d.goals.readBy = .minutes; XCTAssertEqual(d.goals.readGoal, 20); XCTAssertNil(d.goals.readChapters)
        d.goals.readBy = .pages; XCTAssertEqual(d.goals.readGoal, 10)
    }
}

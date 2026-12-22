import XCTest
@testable import BloomCore

final class DinnerPlanTests: XCTestCase {
    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        c.firstWeekday = 1
        return c
    }

    func testAddHoldsThreeAndRefusesRepeats() {
        var plan = DinnerPlan()
        XCTAssertEqual(plan.add(PlannedDish(name: "Tacos"), to: "2026-12-21"), .added)
        XCTAssertEqual(plan.add(PlannedDish(name: "tacos"), to: "2026-12-21"), .duplicate)
        XCTAssertEqual(plan.add(PlannedDish(name: "Rice"), to: "2026-12-21"), .added)
        XCTAssertEqual(plan.add(PlannedDish(name: "Salad"), to: "2026-12-21"), .added)
        XCTAssertEqual(plan.add(PlannedDish(name: "Soup"), to: "2026-12-21"), .full)
        XCTAssertEqual(plan.dishes(on: "2026-12-21").map(\.name), ["Tacos", "Rice", "Salad"])
    }

    func testMoveSwapsAndNeverLosesADinner() {
        var plan = DinnerPlan()
        _ = plan.add(PlannedDish(name: "Tacos"), to: "a")
        XCTAssertEqual(plan.move(from: "a", to: "a"), .unchanged)
        XCTAssertEqual(plan.move(from: "empty", to: "a"), .unchanged)
        XCTAssertEqual(plan.move(from: "a", to: "b"), .moved)
        XCTAssertNil(plan.days["a"])
        _ = plan.add(PlannedDish(name: "Soup"), to: "a")
        XCTAssertEqual(plan.move(from: "a", to: "b"), .swapped)
        XCTAssertEqual(plan.dishes(on: "a").map(\.name), ["Tacos"])
        XCTAssertEqual(plan.dishes(on: "b").map(\.name), ["Soup"])
    }

    func testRemovingTheLastDishEmptiesTheDay() {
        var plan = DinnerPlan()
        _ = plan.add(PlannedDish(name: "Tacos"), to: "a")
        plan.remove(plan.dishes(on: "a")[0].id, from: "a")
        XCTAssertNil(plan.days["a"])
    }

    func testRecentIsNewestFirstWithoutRepeats() {
        var plan = DinnerPlan()
        _ = plan.add(PlannedDish(name: "Tacos"), to: "2026-12-01")
        _ = plan.add(PlannedDish(name: "Soup"), to: "2026-12-02")
        _ = plan.add(PlannedDish(name: "Tacos"), to: "2026-12-03")
        XCTAssertEqual(plan.recent(6).map(\.name), ["Tacos", "Soup"])
        XCTAssertEqual(plan.recent(1).map(\.name), ["Tacos"])
    }

    func testWeekCrossesTheYearAndDaylightSaving() {
        let nye = DinnerCalendar.date("2026-12-31", cal)!
        let week = DinnerCalendar.week(of: nye, cal).map { DinnerCalendar.key($0, cal) }
        XCTAssertEqual(week.first, "2026-12-27")
        XCTAssertEqual(week.last, "2027-01-02")
        // US clocks change Sunday March 14, 2027: still seven different days.
        let dst = DinnerCalendar.week(of: DinnerCalendar.date("2027-03-16", cal)!, cal)
        XCTAssertEqual(Set(dst.map { DinnerCalendar.key($0, cal) }).count, 7)
    }

    func testMonthGridPutsTheFirstUnderItsWeekday() {
        // December 1, 2026 is a Tuesday.
        let grid = DinnerCalendar.monthGrid(of: DinnerCalendar.date("2026-12-21", cal)!, cal)
        XCTAssertEqual(grid.prefix { $0 == nil }.count, 2)
        XCTAssertEqual(grid.compactMap { $0 }.count, 31)
    }

    func testIcons() {
        XCTAssertEqual(DishBook.icon(for: "Chicken Tacos"), "🌮")
        XCTAssertEqual(DishBook.icon(for: "Grilled steak"), "🥩")
        XCTAssertEqual(DishBook.icon(for: "Green beans"), "🫛")
        XCTAssertEqual(DishBook.icon(for: "Mac and cheese"), "🧀")
        XCTAssertEqual(DishBook.icon(for: "Grandma's surprise"), "🍽️")
    }

    func testBoxStaysOnThePicture() {
        let box = BoardBox(x: -0.2, y: 1.4)
        XCTAssertEqual(box.x, 0)
        XCTAssertEqual(box.y, 1)
    }
}

final class DishBookTests: XCTestCase {
    func testMinutesReadsHowPeopleWriteTime() {
        let cases: [(String, Int?)] = [
            ("45 min", 45), ("1 hr 15 min", 75), ("1 1/2 hours", 90), ("1½ hr", 90), ("1/2 hour", 30),
            ("45-60 min", 60), ("90", 90), ("1h15", 75), ("2 hours", 120), ("", nil), ("a while", nil)
        ]
        for (text, expected) in cases { XCTAssertEqual(DishBook.minutes(text), expected, text) }
    }

    func testCategoryGuesses() {
        let cases: [(String, DishCategory)] = [
            ("Chicken and rice", .mains), ("Rice", .sides), ("Rice pudding", .desserts), ("Chicken pot pie", .mains),
            ("Apple pie", .desserts), ("Caesar salad", .salads), ("Iced tea", .drinks), ("Steak", .mains),
            ("Teriyaki bowls", .mains), ("Blueberry pancakes", .mains), ("Garlic bread", .sides)
        ]
        for (name, expected) in cases { XCTAssertEqual(DishBook.category(for: name), expected, name) }
    }

    func testEveryCategoryHasAStarter() {
        for kind in DishCategory.allCases {
            XCTAssertTrue(DishBook.ideas.contains { DishBook.category(for: $0) == kind }, kind.rawValue)
        }
    }

    func testCaloriesFromARecipePage() {
        XCTAssertEqual(RecipeParse.calories(["calories": "540 kcal"]), 540)
        XCTAssertEqual(RecipeParse.calories(["calories": "1,040 calories"]), 1040)
        XCTAssertEqual(RecipeParse.calories(["calories": 320]), 320)
        XCTAssertNil(RecipeParse.calories(["calories": "unknown"]))
        XCTAssertNil(RecipeParse.calories(nil))
    }
}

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

    func testSevenDaysAlwaysLeadWithTodayAndNeverSkipOrRepeatOne() {
        // A Saturday, and pages that cross the new year and a clock change.
        for today in ["2027-01-02", "2026-12-31", "2027-03-10"].map({ DinnerCalendar.date($0, cal)! }) {
            let evening = cal.date(byAdding: .hour, value: 21, to: today)!
            XCTAssertEqual(DinnerCalendar.sevenDays(holding: evening, today: evening, cal).first, today)
            var keys: [String] = []
            for page in -2...2 {
                let anchor = cal.date(byAdding: .day, value: page * 7, to: evening)!
                keys += DinnerCalendar.sevenDays(holding: anchor, today: evening, cal).map { DinnerCalendar.key($0, cal) }
            }
            XCTAssertEqual(keys, (-14..<21).map { DinnerCalendar.key(cal.date(byAdding: .day, value: $0, to: today)!, cal) })
        }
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
        XCTAssertEqual(DishBook.icon(for: "Pot roast"), "🍖")
        XCTAssertEqual(DishBook.icon(for: "Roast chicken"), "🍗")
        XCTAssertEqual(DishBook.icon(for: "Grandma's surprise"), "🍽️")
        for idea in DishBook.ideas where idea != "Eating out" {
            XCTAssertNotEqual(DishBook.icon(for: idea), "🍽️", "\(idea) has no picture")
        }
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

final class BoardReaderTests: XCTestCase {
    private func line(_ text: String, _ y: Double, x: Double = 0.15, to maxX: Double = 0.6, height: Double = 0.04) -> BoardText {
        BoardText(text, minX: x, maxX: maxX, minY: y - height / 2, maxY: y + height / 2)
    }

    func testAWeeklyMenuGetsOneBoxPerDay() {
        let names = ["Sun Pot roast", "Mon: Tacos", "Tues Salmon", "Wednesdoy eggs", "Thu", "FRIDAY pizza", "Sat Leftovers"]
        var texts = [line("Dinner Menu", 0.1, x: 0.3, height: 0.06)]
        for (i, name) in names.enumerated() {
            texts.append(line(name, 0.23 + Double(i) * 0.108))
            texts.append(line("thaw night before", 0.24 + Double(i) * 0.108, x: 0.67, to: 0.97, height: 0.02))
        }
        let boxes = BoardReader.boxes(for: texts.shuffled())
        XCTAssertEqual(boxes.map(\.day), [1, 2, 3, 4, 5, 6, 7])
        XCTAssertEqual(Set(boxes.map(\.x)).count, 1, "one tidy column")
        XCTAssertEqual(boxes[0].right ?? 0, 0.97, accuracy: 0.001)

        // Tapping the dinner finds its box; the title and the margin find none.
        XCTAssertEqual(BoardReader.box(at: 0.5, 0.34, in: boxes)?.day, 2)
        XCTAssertNil(BoardReader.box(at: 0.5, 0.1, in: boxes))
        XCTAssertNil(BoardReader.box(at: 0.02, 0.34, in: boxes))
    }

    func testDaysInColumnsStayInTheirColumns() {
        let texts = [line("Mon", 0.2, x: 0.1, to: 0.2), line("Tue", 0.2, x: 0.4, to: 0.5), line("Wed", 0.2, x: 0.7, to: 0.8)]
        let boxes = BoardReader.boxes(for: texts)
        XCTAssertEqual(boxes.map(\.day), [2, 3, 4])
        XCTAssertEqual(BoardReader.box(at: 0.45, 0.2, in: boxes)?.day, 3)
    }

    func testAListWithoutDaysSkipsItsTitle() {
        let texts = [line("This Week", 0.1, height: 0.1), line("Tacos", 0.3), line("Soup", 0.4), line("Fries", 0.5)]
        XCTAssertEqual(BoardReader.boxes(for: texts).map { ($0.y * 10).rounded() }, [3, 4, 5])
        XCTAssertTrue(BoardReader.boxes(for: []).isEmpty)
    }

    func testFoodIsNotADay() {
        for food in ["Fries", "Sundae bar", "Monkey bread", "Satay", "Wedge salad"] { XCTAssertNil(BoardReader.weekday(food), food) }
    }

    func testBoxesSavedBeforeStillOpen() throws {
        let old = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","x":0.1,"y":0.2,"checked":true}"#
        let box = try JSONDecoder().decode(BoardBox.self, from: Data(old.utf8))
        XCTAssertNil(box.right)
        XCTAssertNil(BoardReader.box(at: 0.1, 0.2, in: [box]))
    }
}

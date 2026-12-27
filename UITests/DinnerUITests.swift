import XCTest

final class DinnerUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        // Swiping up on Kitchen, from the calculator, opens this week.
        swipeUpOnKitchen()
        XCTAssertTrue(app.staticTexts["This week"].waitForExistence(timeout: 10))
    }

    private func button(_ text: String) -> XCUIElement {
        let match = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        XCTAssertTrue(match.waitForExistence(timeout: 10), "no button saying \(text) among \(app.buttons.allElementsBoundByIndex.map(\.label))")
        return match
    }

    /// A thumb-length flick. The element's own swipeUp() stays inside its 38pt.
    private func swipeUpOnKitchen() {
        let start = button("Kitchen").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -110)))
    }

    /// A dish in the tray, by its exact name: planned days contain it too.
    private func dish(_ name: String) -> XCUIElement {
        let match = app.buttons[name].firstMatch
        XCTAssertTrue(match.waitForExistence(timeout: 10), "no dish called \(name)")
        return match
    }

    override func tearDown() {
        if (testRun?.failureCount ?? 0) > 0 { shot("failed-" + name.filter(\.isLetter)) }
        super.tearDown()
    }

    /// A drop only counts once the finger has settled over the target.
    private func drag(_ from: XCUIElement, to: XCUIElement) {
        from.press(forDuration: 1.2, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 4)
    }

    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 0.9)   // let the springs settle
        let name = min(app.frame.width, app.frame.height) > 400 ? "big-" + name : name
        try? XCUIScreen.main.screenshot().pngRepresentation
            .write(to: URL(fileURLWithPath: "/tmp/bloom-shots/\(name).png"))
    }

    // MARK: Nothing on top of anything else

    /// Everything she can read or tap, cut down to the part that is on screen.
    private func visible(_ e: XCUIElementSnapshot, in clip: CGRect, above floor: CGFloat) -> [(name: String, frame: CGRect)] {
        var clip = clip
        if e.elementType == .scrollView {
            clip = clip.intersection(e.frame)
            // The page scrolls under the dish strip; the strip's own row doesn't.
            if !clip.isNull, e.frame.height > 200 { clip.size.height = max(min(clip.maxY, floor) - clip.minY, 0) }
        }
        if [.button, .staticText, .textField].contains(e.elementType) {
            let part = e.frame.intersection(clip)
            return !part.isNull && part.width > 4 && part.height > 4 ? [(e.label, part)] : []
        }
        return e.children.flatMap { visible($0, in: clip, above: floor) }
    }

    private func checkNothingOverlaps(_ screen: String, file: StaticString = #filePath, line: UInt = #line) throws {
        Thread.sleep(forTimeInterval: 1)
        let floor = ["Hide dishes", "Show dishes"].map { app.buttons[$0] }.filter(\.exists).map(\.frame.minY).min()
            ?? .greatestFiniteMagnitude
        let items = visible(try app.snapshot(), in: app.frame, above: floor)
        XCTAssertGreaterThan(items.count, 5, screen, file: file, line: line)
        for (i, a) in items.enumerated() {
            for b in items[(i + 1)...] {
                let shared = a.frame.intersection(b.frame)
                XCTAssertFalse(!shared.isNull && shared.width > 4 && shared.height > 4,
                               "\(screen): '\(a.name)' \(a.frame) is on top of '\(b.name)' \(b.frame)", file: file, line: line)
            }
        }
    }

    /// Today is never tucked behind the dishes, even on the smallest phone.
    private func checkTodayShows() {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US")
        format.dateFormat = "EEEE, MMM d"
        XCTAssertLessThanOrEqual(button(format.string(from: Date()) + ",").frame.maxY,
                                 button("Hide dishes").frame.minY + 1)
    }

    func testNothingOverlaps() throws {
        continueAfterFailure = true   // list every clash in one run
        try checkNothingOverlaps("week")
        dish("Tacos").tap()
        try checkNothingOverlaps("dish in hand")
        button("Put it back").tap()
        button("Hide dishes").tap()
        try checkNothingOverlaps("week, dishes hidden")
        shot("19-week")
        button("Show dishes").tap()
        button("Month").tap()
        try checkNothingOverlaps("month")
        checkTodayShows()
        shot("20-month")
        button("Whiteboard").tap()
        try checkNothingOverlaps("whiteboard")
        button("Recipe").tap()
        try checkNothingOverlaps("recipe form")
        shot("21-recipe")
        swipeUpOnKitchen()
        XCUIDevice.shared.orientation = .landscapeLeft
        try checkNothingOverlaps("week, sideways")
        shot("22-week-sideways")
        XCUIDevice.shared.orientation = .portrait
    }

    func testARecipeBringsItsTimeAndCalories() {
        button("Recipe").tap()
        for (field, text) in [("Recipe name", "Meatloaf"), ("45 min", "1 hr 10 min"), ("Calories", "540")] {
            let box = app.textFields[field]
            XCTAssertTrue(box.waitForExistence(timeout: 5), field)
            box.tap()
            box.typeText(text)
            app.buttons["Done"].firstMatch.tap()   // the next box may sit under the keyboard
        }
        shot("12-recipe-form")
        button("Save to My Recipes").tap()

        swipeUpOnKitchen()   // Kitchen was left on Recipe: a plain tap would stay there
        button("Show All").tap()
        button("My recipes").tap()
        shot("13-my-recipes-filter")
        dish("Meatloaf").tap()
        button("nothing planned").tap()
        let day = button(", Meatloaf")
        XCTAssertEqual(day.value as? String, "1 hr 10 min, 540 cal")
        shot("14-week-with-summary")
    }

    func testSearchFindsADinner() {
        let field = app.textFields["Search dinners"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("lasag")
        button("Clear search").tap()
        field.tap()
        field.typeText("spag")
        XCTAssertTrue(dish("Spaghetti").isHittable)
        XCTAssertFalse(app.buttons["Tacos"].exists)
        shot("23-search")
        field.typeText("\n")   // return takes the best match in hand
        XCTAssertTrue(app.staticTexts["Now tap a day for Spaghetti"].waitForExistence(timeout: 3))
        button("Put it back").tap()
        XCTAssertTrue(dish("Tacos").exists)
    }

    func testTheDayBoxShowsItsDateAndDoesNotOpenTheDay() {
        let day = button("nothing planned")
        let box = day.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: 27, dy: 0))
        box.tap()
        shot("24-date-shown")
        XCTAssertFalse(app.textFields["Add a dish"].exists)
        box.tap()
        day.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5)).tap()
        XCTAssertTrue(app.textFields["Add a dish"].waitForExistence(timeout: 5))
    }

    func testVisualizeIsAwayUntilSwitchedOn() {
        XCTAssertFalse(app.buttons["Visualize"].exists)
        setFeature("Visualize", shot: "25-features")
        XCTAssertTrue(app.buttons["Visualize"].waitForExistence(timeout: 5))
        app.buttons["Visualize"].tap()
        setFeature("Visualize")   // off again while standing on it
        XCTAssertTrue(app.staticTexts["This week"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Visualize"].exists)
    }

    private func setFeature(_ name: String, shot picture: String? = nil) {
        button("Settings").tap()
        if picture != nil { shot("26-settings") }
        button("Features").tap()
        let toggle = app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        if let picture { shot(picture) }
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        app.navigationBars.buttons.firstMatch.tap()
        button("Done").tap()
    }

    func testPinchFlipsWeekAndMonth() {
        app.scrollViews.firstMatch.pinch(withScale: 0.4, velocity: -2)
        XCTAssertTrue(app.staticTexts["This month"].waitForExistence(timeout: 5))
        app.scrollViews.firstMatch.pinch(withScale: 2.5, velocity: 2)
        XCTAssertTrue(app.staticTexts["This week"].waitForExistence(timeout: 5))
    }

    func testDarkModeAndLandscape() {
        setDarkMode()
        shot("15-dark-week")
        XCUIDevice.shared.orientation = .landscapeLeft
        shot("16-dark-landscape")
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(app.staticTexts["This week"].waitForExistence(timeout: 5))
        setDarkMode()   // back to her usual palette for the other tests
    }

    private func setDarkMode() {
        button("Settings").tap()
        let toggle = app.switches.firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        button("Done").tap()
        XCTAssertTrue(app.staticTexts["This week"].waitForExistence(timeout: 5))
    }

    func testPlanningByDrag() {
        // Hold a dish and drag it onto an open day.
        dish("Tacos").tap()
        button("nothing planned").tap()
        drag(dish("Spaghetti"), to: button("nothing planned"))
        XCTAssertTrue(button(", Spaghetti").exists)

        // Drag one dinner onto the other: they trade places, neither is lost.
        let tacosDay = button(", Tacos").label.replacingOccurrences(of: ", Tacos", with: "")
        drag(button(", Tacos"), to: button(", Spaghetti"))
        XCTAssertTrue(button(tacosDay + ", Spaghetti").exists)
        XCTAssertTrue(button(", Tacos").exists)
        shot("3-week-dragged")
    }

    func testPlanningByTap() {
        shot("1-week-empty")

        // Tap a dish, tap a day.
        dish("Tacos").tap()
        shot("2-dish-in-hand")
        button("nothing planned").tap()
        XCTAssertTrue(button(", Tacos").exists)

        // Tapping a day with nothing in hand opens it.
        button(", Tacos").tap()
        let field = app.textFields["Add a dish"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Rice\n")
        shot("4-day-sheet")
        // Still typing: the next dish goes straight in, and nothing is hidden.
        field.typeText("Nachos")   // not a starter dish, so only this sheet offers it
        XCTAssertTrue(dish("Nachos").isHittable)
        shot("4b-day-sheet-typing")
        field.typeText("\n")
        app.navigationBars.buttons["Done"].tap()
        XCTAssertTrue(button(", Tacos, Rice, Nachos").exists)

        button("Month").tap()
        shot("5-month")
        checkTodayShows()
        XCTAssertTrue(button(", Tacos, Rice, Nachos").exists)
    }

    func testHidingTheDishesEvenWhileTyping() {
        button("Hide dishes").tap()
        XCTAssertFalse(app.buttons["Tacos"].waitForExistence(timeout: 1))
        shot("17-tray-folded")

        // Remembered after closing the app, and days still open for planning.
        app.terminate()
        app.launch()
        swipeUpOnKitchen()
        button("Show dishes").tap()

        app.textFields["Search dinners"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        app.textFields["Search dinners"].typeText("Enchil")
        XCTAssertTrue(dish("Enchil").isHittable, "her dish must sit above the keyboard")
        shot("18-tray-typing")
        button("Hide dishes").tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(button("Show dishes").isHittable)
        XCTAssertTrue(button("Kitchen").isHittable, "the tabs come back")
        button("Show dishes").tap()
    }

    func testWhiteboardCheckboxes() {
        button("Whiteboard").tap()
        shot("6-whiteboard-empty")
        button("Choose one from Photos").tap()
        let photo = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo'")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 30), app.debugDescription)
        // The picker runs in another process, so its cells never report as tappable.
        Thread.sleep(forTimeInterval: 2)
        photo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        // It reads the menu and puts a box beside every day by itself.
        let picture = app.images["Whiteboard picture"].firstMatch
        XCTAssertTrue(picture.waitForExistence(timeout: 15), app.debugDescription)
        let saturday = app.buttons["Remove checkbox, Saturday"]
        XCTAssertTrue(saturday.waitForExistence(timeout: 40), app.debugDescription)
        shot("7-boxes-found")
        // Her own box, anywhere she likes; and one she doesn't want.
        picture.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.12)).tap()
        saturday.tap()

        button("Check off").tap()
        XCTAssertTrue(app.staticTexts["0 of 7 done"].waitForExistence(timeout: 3))
        // Tapping the dinner is enough: "Tacos", not the little box.
        picture.coordinate(withNormalizedOffset: CGVector(dx: 0.32, dy: 0.34)).tap()
        XCTAssertTrue(app.staticTexts["1 of 7 done"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.buttons["Checkbox, Monday"].firstMatch.value as? String, "checked")
        shot("8-checked-off")
        // The controls have their own space above and below the picture.
        for control in ["Close picture", "Check off", "Edit boxes", "Turn sideways"] {
            XCTAssertFalse(picture.frame.intersects(button(control).frame), "\(control) covers the picture")
        }

        // A tap on empty board hides everything but the X, and never adds a box.
        picture.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.96)).tap()
        // (The page behind also says "1 of 7 done", so look for a control.)
        XCTAssertTrue(app.buttons["Edit boxes"].waitForNonExistence(timeout: 3))
        XCTAssertTrue(button("Close picture").isHittable)
        shot("8b-only-the-x")

        // Turning the phone fills the screen the other way and keeps it open.
        XCUIDevice.shared.orientation = .landscapeLeft
        shot("10-landscape")
        XCTAssertTrue(button("Close picture").isHittable)
        XCTAssertGreaterThan(picture.frame.height, app.frame.height * 0.98)
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(app.buttons["Edit boxes"].waitForExistence(timeout: 5))

        // The turn button does the same for a phone locked upright.
        button("Turn sideways").tap()
        shot("10b-turned")
        XCTAssertGreaterThan(app.frame.width, app.frame.height)

        // X goes straight back to the app, right way up.
        button("Close picture").tap()
        XCTAssertTrue(button("Kitchen").waitForExistence(timeout: 5))
        shot("11-back-in-the-app")
        XCTAssertLessThan(app.frame.width, app.frame.height)
        XCTAssertTrue(app.staticTexts["1 of 7 done"].exists)
        button("Archive").tap()
        shot("11b-archive")

        // Finishing the week.
        button("full screen").tap()
        for box in app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Checkbox'")).allElementsBoundByIndex
        where box.value as? String == "not checked" { box.tap() }
        XCTAssertTrue(app.staticTexts["All 7 done"].waitForExistence(timeout: 3))
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/bloom-shots/9-all-done.png"))
        picture.pinch(withScale: 2, velocity: 2)
        shot("9-zoomed")
        button("Close picture").tap()
    }
}

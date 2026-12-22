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
        XCTAssertTrue(match.waitForExistence(timeout: 10), "no button saying \(text)")
        return match
    }

    /// A thumb-length flick. The element's own swipeUp() stays inside its 38pt.
    private func swipeUpOnKitchen() {
        let start = button("Kitchen").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -110)))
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
        try? XCUIScreen.main.screenshot().pngRepresentation
            .write(to: URL(fileURLWithPath: "/tmp/bloom-shots/\(name).png"))
    }

    func testARecipeBringsItsTimeAndCalories() {
        button("Recipe").tap()
        for (field, text) in [("Recipe name", "Meatloaf"), ("45 min", "1 hr 10 min"), ("Calories", "540")] {
            let box = app.textFields[field]
            XCTAssertTrue(box.waitForExistence(timeout: 5), field)
            box.tap()
            box.typeText(text)
        }
        app.buttons["Done"].firstMatch.tap()
        shot("12-recipe-form")
        button("Save to My Recipes").tap()

        swipeUpOnKitchen()   // Kitchen was left on Recipe: a plain tap would stay there
        button("Find or type a dish").tap()
        button("Show All").tap()
        button("My recipes").tap()
        shot("13-my-recipes-filter")
        button("Meatloaf").tap()
        button("nothing planned").tap()
        let day = button(", Meatloaf")
        XCTAssertEqual(day.value as? String, "1 hr 10 min, 540 cal")
        shot("14-week-with-summary")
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
        button("Theme and colors").tap()
        let toggle = app.switches.firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        button("Done").tap()
        XCTAssertTrue(app.staticTexts["This week"].waitForExistence(timeout: 5))
    }

    func testPlanningByDrag() {
        // Hold a dish and drag it onto an open day.
        button("Tacos").tap()
        button("nothing planned").tap()
        drag(button("Spaghetti"), to: button("nothing planned"))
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
        button("Tacos").tap()
        shot("2-dish-in-hand")
        button("nothing planned").tap()
        XCTAssertTrue(button(", Tacos").exists)

        // Tapping a day with nothing in hand opens it.
        button(", Tacos").tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Rice\n")
        shot("4-day-sheet")
        button("Done").tap()
        XCTAssertTrue(button(", Tacos, Rice").exists)

        button("Month").tap()
        shot("5-month")
        XCTAssertTrue(button(", Tacos, Rice").exists)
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

        let picture = app.images["Whiteboard picture"].firstMatch
        XCTAssertTrue(picture.waitForExistence(timeout: 15), app.debugDescription)
        for y in [0.3, 0.5, 0.7] {
            picture.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: y)).tap()
        }
        XCTAssertTrue(app.staticTexts["0 of 3 done"].waitForExistence(timeout: 3))
        shot("7-boxes-added")

        button("Check off").tap()
        app.buttons["Checkbox"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["1 of 3 done"].waitForExistence(timeout: 3))
        // A stray tap on the picture must not add a box in this mode.
        picture.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.9)).tap()
        XCTAssertTrue(app.staticTexts["1 of 3 done"].exists)
        shot("8-checked-off")

        // Boxes ride along when she zooms in, and still take taps.
        picture.pinch(withScale: 2, velocity: 2)
        shot("9-zoomed")

        // Turning the phone must not close the picture.
        XCUIDevice.shared.orientation = .landscapeLeft
        shot("10-landscape")
        XCTAssertTrue(app.staticTexts["1 of 3 done"].exists)
        XCUIDevice.shared.orientation = .portrait

        button("Done").tap()
        shot("11-archive")
        XCTAssertTrue(app.staticTexts["1 of 3 done"].exists)
    }
}

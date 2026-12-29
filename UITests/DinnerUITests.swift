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

    /// The dishes stay folded until wanted, and remember being left out.
    private func dishes(out: Bool) {
        let toggle = app.buttons[out ? "Show dishes" : "Hide dishes"]
        if toggle.waitForExistence(timeout: 2) { toggle.tap() }
        XCTAssertTrue(app.buttons[out ? "Hide dishes" : "Show dishes"].waitForExistence(timeout: 5))
    }

    /// A day by how far it is from today, planned or not.
    private func day(_ ahead: Int) -> XCUIElement {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US")
        format.dateFormat = "EEEE, MMM d"
        return button(format.string(from: Calendar.current.date(byAdding: .day, value: ahead, to: Date())!) + ",")
    }

    override func tearDown() {
        if (testRun?.failureCount ?? 0) > 0 { shot("failed-" + name.filter(\.isLetter)) }
        super.tearDown()
    }

    /// A drop only counts once the finger has settled over the target.
    /// Holding much longer before moving is no safer: iOS gives up on a pickup
    /// that sits still, and by 4 seconds always does.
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
        XCTAssertLessThanOrEqual(day(0).frame.maxY,
                                 button("Hide dishes").frame.minY + 1)
    }

    func testNothingOverlaps() throws {
        continueAfterFailure = true   // list every clash in one run
        dishes(out: true)
        try checkNothingOverlaps("week")
        checkTodayShows()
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
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), field)
            Thread.sleep(forTimeInterval: 0.6)   // the keyboard swaps between boxes; let it land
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
        XCTAssertEqual(button(", Meatloaf").value as? String, "1 hr 10 min, 540 cal")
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
        dishes(out: true)
        XCTAssertTrue(dish("Tacos").exists)
    }

    /// The new way in: tap an empty day, the dishes come up, tap one, done.
    func testTapADayThenADish() throws {
        dishes(out: false)
        XCTAssertFalse(app.buttons["Tacos"].exists)
        // The lowest empty day: the one the rising dishes would cover.
        let empty = try XCTUnwrap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'nothing planned'")).allElementsBoundByIndex.last)
        let label = empty.label.replacingOccurrences(of: "nothing planned", with: "")
        for _ in 1...3 where button(label).frame.maxY > button("Show dishes").frame.minY {
            app.swipeUp()   // she can't tap what the search bar covers either
        }
        button(label).tap()
        // The first dish on the strip: the others may be past its edge.
        XCTAssertTrue(dish("Tacos").waitForExistence(timeout: 5))
        shot("27-day-waiting")
        let names = ["Tacos", "Spaghetti", "Rice", "Nachos", "Pizza", "Meatloaf", "Burgers"]
        let choice = try XCTUnwrap(names.first { name in
            let pill = app.buttons[name].firstMatch
            return pill.exists && pill.frame.minX >= 0 && pill.frame.maxX < app.frame.width - 30
        })
        XCTAssertLessThanOrEqual(dish(choice).frame.maxY, app.buttons["tab-kitchen"].frame.minY + 1)
        XCTAssertTrue(app.textFields.matching(NSPredicate(format: "label BEGINSWITH 'Dinner for' OR placeholderValue BEGINSWITH 'Dinner for'")).firstMatch.exists)
        XCTAssertLessThanOrEqual(button(label).frame.maxY, button("Hide dishes").frame.minY + 1, "the day she tapped stays in view")
        // Changing her mind puts it all away; a second try plans it.
        button(label).tap()
        XCTAssertTrue(app.buttons["Show dishes"].waitForExistence(timeout: 5))
        button(label).tap()
        dish(choice).tap()
        XCTAssertTrue(button(label + choice).exists)
        XCTAssertTrue(app.buttons["Show dishes"].waitForExistence(timeout: 5), "and the dishes tuck away again")
        shot("28-tonight")
    }

    /// Tonight on top must not cost her any other day.
    func testEveryDayIsStillReachable() {
        dishes(out: false)
        for ahead in 0..<7 { XCTAssertTrue(day(ahead).exists, "day \(ahead)") }
        button("Next week").tap()
        for ahead in 7..<14 { XCTAssertTrue(day(ahead).exists, "day \(ahead)") }
        button("Previous week").tap()
        button("Previous week").tap()
        for ahead in -7..<0 { XCTAssertTrue(day(ahead).exists, "day \(ahead)") }
        shot("29-last-week")
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Back to today'")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["This week"].waitForExistence(timeout: 5))
    }

    /// Icons without names: they must hold still, be easy to hit, and still say
    /// what they are to VoiceOver.
    func testTabsHoldStillAndKeepTheirNames() {
        let tabs = ["calc": "Calculator", "proj": "Projection", "lists": "Lists", "kitchen": "Kitchen",
                    "tools": "Tools", "budget": "Budget", "music": "Music"]
        let places = Dictionary(uniqueKeysWithValues: tabs.keys.map { ($0, app.buttons["tab-" + $0].frame) })
        for (tab, name) in tabs {
            let button = app.buttons["tab-" + tab]
            XCTAssertEqual(button.label, name)
            XCTAssertGreaterThanOrEqual(button.frame.width, 44, name)
            XCTAssertGreaterThanOrEqual(button.frame.height, 44, name)
        }
        for tab in tabs.keys.sorted() {
            app.buttons["tab-" + tab].tap()
            Thread.sleep(forTimeInterval: 0.6)
            XCTAssertTrue(app.buttons["tab-" + tab].isSelected, tab)
            for (other, place) in places {
                XCTAssertEqual(app.buttons["tab-" + other].frame.minX, place.minX, accuracy: 1, "\(other) moved when \(tab) was chosen")
            }
            shot("30-tab-\(tab)")
        }
    }

    func testTheDayBoxShowsItsDateAndDoesNotOpenTheDay() {
        dishes(out: false)
        let tomorrow = day(1)
        let box = tomorrow.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: 27, dy: 0))
        box.tap()
        shot("24-date-shown")
        XCTAssertFalse(app.textFields["Add a dish"].exists)
        XCTAssertTrue(app.buttons["Show dishes"].exists)
        box.tap()
        XCTAssertFalse(app.textFields["Add a dish"].exists)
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
        dishes(out: true)
        // Hold a dish and drag it onto an open day.
        dish("Tacos").tap()
        button("nothing planned").tap()
        drag(dish("Spaghetti"), to: button("nothing planned"))
        XCTAssertTrue(button(", Spaghetti").exists)

        // Drag one dinner onto the other: they trade places, neither is lost.
        // Back and forth, because a day once kept its old name only now and then.
        var tacos = button(", Tacos").label.replacingOccurrences(of: ", Tacos", with: "")
        var spaghetti = button(", Spaghetti").label.replacingOccurrences(of: ", Spaghetti", with: "")
        for _ in 1...4 {
            drag(button(tacos + ", Tacos"), to: button(spaghetti + ", Spaghetti"))
            swap(&tacos, &spaghetti)
            XCTAssertTrue(button(tacos + ", Tacos").exists)
            XCTAssertTrue(button(spaghetti + ", Spaghetti").exists)
        }
        shot("3-week-dragged")
    }

    func testPlanningByTap() {
        dishes(out: true)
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
        // Leaving them out is remembered after closing the app, and so is hiding.
        dishes(out: true)
        app.terminate()
        app.launch()
        swipeUpOnKitchen()
        button("Hide dishes").tap()
        XCTAssertFalse(app.buttons["Tacos"].waitForExistence(timeout: 1))
        shot("17-tray-folded")
        app.terminate()
        app.launch()
        swipeUpOnKitchen()
        XCTAssertTrue(button("Show dishes").isHittable)

        app.textFields["Search dinners"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        app.textFields["Search dinners"].typeText("Enchil")
        XCTAssertTrue(dish("Enchil").isHittable, "her dish must sit above the keyboard")
        shot("18-tray-typing")
        button("Hide dishes").tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(button("Show dishes").isHittable)
        XCTAssertTrue(button("Kitchen").isHittable, "the tabs come back")
    }

    func testWhiteboardCheckboxes() {
        button("Whiteboard").tap()
        shot("6-whiteboard-empty")
        button("Choose one from Photos").tap()
        let photo = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo'")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 90), app.debugDescription)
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

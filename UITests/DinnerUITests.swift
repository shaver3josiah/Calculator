import XCTest

final class DinnerUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        button("Kitchen").tap()
    }

    private func button(_ text: String) -> XCUIElement {
        let match = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        XCTAssertTrue(match.waitForExistence(timeout: 10), "no button saying \(text)")
        return match
    }

    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 0.9)   // let the springs settle
        try? XCUIScreen.main.screenshot().pngRepresentation
            .write(to: URL(fileURLWithPath: "/tmp/bloom-shots/\(name).png"))
    }

    func testPlanningByTapAndByDrag() {
        shot("1-week-empty")

        // Tap a dish, tap a day.
        button("Tacos").tap()
        shot("2-dish-in-hand")
        button("nothing planned").tap()
        XCTAssertTrue(button(", Tacos").exists)

        // Hold a dish and drag it onto the next open day.
        button("Spaghetti").press(forDuration: 0.8, thenDragTo: button("nothing planned"))
        XCTAssertTrue(button(", Spaghetti").exists)

        // Drag one dinner onto the other: they trade places, neither is lost.
        let tacoDay = button(", Tacos").label.replacingOccurrences(of: ", Tacos", with: "")
        button(", Tacos").press(forDuration: 0.8, thenDragTo: button(", Spaghetti"))
        XCTAssertTrue(button(tacoDay + ", Spaghetti").exists)
        XCTAssertTrue(button(", Tacos").exists)
        shot("3-week-planned")

        // Tapping a day with nothing in hand opens it.
        button(", Tacos").tap()
        button("Rice").tap()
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
        photo.tap()

        let picture = app.images["Whiteboard picture"]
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

import XCTest

/// Opens a page, films it, leaves it alone, then does it again on another page.
/// Marker files tell the script when the page has been left alone long enough.
final class ProfileUITests: XCTestCase {
    private let app = XCUIApplication()
    private let out = "/tmp/bloom-prof/"

    private func shot(_ name: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: out + "shots/" + name + ".png"))
    }

    /// Frames named by tenths of a second since the page opened.
    private func film(_ name: String, seconds: Double) {
        let start = Date()
        while -start.timeIntervalSinceNow < seconds {
            shot(String(format: "%@-%04d", name, Int(-start.timeIntervalSinceNow * 10)))
            Thread.sleep(forTimeInterval: 0.15)
        }
    }

    private func leaveAlone(_ name: String, since start: Date) {
        Thread.sleep(forTimeInterval: max(0, 45 + start.timeIntervalSinceNow))
        shot(name + "-still-a")
        FileManager.default.createFile(atPath: out + "go-" + name, contents: nil)
        Thread.sleep(forTimeInterval: 16)
        shot(name + "-still-b")
    }

    func testPages() {
        app.launch()
        var start = Date()
        film("launch", seconds: 30)
        leaveAlone("launch", since: start)

        // By place, not by name: the bar is seven equal slots in every version.
        let kitchen = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Kitchen'")).firstMatch
        XCTAssertTrue(kitchen.waitForExistence(timeout: 10))
        let y = kitchen.frame.midY
        func tap(_ slot: Int) {
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: app.frame.width * (CGFloat(slot) + 0.5) / 7, dy: y)).tap()
        }
        tap(1)
        start = Date()
        film("tab", seconds: 30)
        leaveAlone("tab", since: start)
        for slot in [2, 3, 4, 5, 6, 0] {
            tap(slot)
            Thread.sleep(forTimeInterval: 1.5)
            shot("page-\(slot)")
        }
    }
}

import XCTest

/// Steady use for the profiler to watch. Each test drops a marker file when it starts.
final class ProfileUITests: XCTestCase {
    private let app = XCUIApplication()

    private func run(_ name: String, seconds: Double = 24, _ step: (Int) -> Void) {
        app.launch()
        Thread.sleep(forTimeInterval: 4)   // splash
        FileManager.default.createFile(atPath: "/tmp/bloom-prof/go-" + name, contents: nil)
        let end = Date().addingTimeInterval(seconds)
        var i = 0
        while Date() < end { step(i); i += 1 }
        try? "\(i)".write(toFile: "/tmp/bloom-prof/steps-" + name, atomically: true, encoding: .utf8)
    }

    func testKeys() {
        let keys = ["7", "8", "+", "4", "=", "9", "÷", "3", "=", "AC"]
        run("keys") { app.buttons[keys[$0 % keys.count]].firstMatch.tap() }
    }

    /// Taps by place, not by name: the bar is seven equal slots in every version.
    func testTabs() {
        let order = [1, 2, 3, 4, 5, 6, 0]
        var y: CGFloat = 0
        func tap(_ slot: Int) {
            if y == 0 {
                let kitchen = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Kitchen'")).firstMatch
                XCTAssertTrue(kitchen.waitForExistence(timeout: 10))
                y = kitchen.frame.midY
            }
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: app.frame.width * (CGFloat(slot) + 0.5) / 7, dy: y)).tap()
        }
        run("tabs") { tap(order[$0 % 7]) }
        for slot in order {   // proof that each tap really opened its page
            tap(slot)
            Thread.sleep(forTimeInterval: 0.8)
            try? XCUIScreen.main.screenshot().pngRepresentation
                .write(to: URL(fileURLWithPath: "/tmp/bloom-prof/tab-\(slot).png"))
        }
    }
}

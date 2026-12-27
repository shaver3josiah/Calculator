import XCTest
import BloomCore
@testable import Bloom

/// The parts of Dinners that could lose or bloat her data.
@MainActor
final class DinnerStoreTests: XCTestCase {
    private func freshStore() -> DinnerStore {
        JSONStore.shared.remove(.dinners)
        JSONStore.shared.remove(.whiteboards)
        return DinnerStore()
    }

    override func tearDown() {
        JSONStore.shared.remove(.dinners)
        JSONStore.shared.remove(.whiteboards)
        super.tearDown()
    }

    /// Noise is the worst case for JPEG: a real whiteboard is far smaller.
    private func cameraPicture(_ size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            for (i, line) in ["Mon  Tacos", "Tue  Salmon + rice", "Wed  Leftovers", "Thu  Chili"].enumerated() {
                line.draw(at: CGPoint(x: 300, y: 300 + i * 600), withAttributes: [
                    .font: UIFont.systemFont(ofSize: 220), .foregroundColor: UIColor.blue,
                ])
            }
        }
    }

    func testPictureIsShrunkKeptAndSurvivesRelaunch() throws {
        let store = freshStore()
        let board = try XCTUnwrap(store.keep(cameraPicture(CGSize(width: 4032, height: 3024))))
        defer { BoardFiles.delete(board.id) }

        let saved = try XCTUnwrap(UIImage(contentsOfFile: BoardFiles.url(board.id).path))
        XCTAssertEqual(saved.size.width, 2000, accuracy: 1)
        XCTAssertEqual(saved.size.height, 1500, accuracy: 1)
        XCTAssertLessThan(BoardFiles.bytes([board.id]), 1_000_000)

        store.editBoxes(board.id) { $0.append(BoardBox(x: 0.5, y: 0.25, checked: true)) }
        JSONStore.shared.flush()
        let relaunched = DinnerStore()
        XCTAssertEqual(relaunched.board(board.id)?.boxes, store.board(board.id)?.boxes)
        XCTAssertEqual(relaunched.boardsThisWeek.map(\.id), [board.id])
    }

    func testSmallPicturesAreNeverEnlarged() throws {
        let store = freshStore()
        let board = try XCTUnwrap(store.keep(cameraPicture(CGSize(width: 800, height: 600))))
        defer { BoardFiles.delete(board.id) }
        XCTAssertEqual(UIImage(contentsOfFile: BoardFiles.url(board.id).path)?.size.width, 800)
    }

    func testDeletingABoardDeletesItsPicture() throws {
        let store = freshStore()
        let board = try XCTUnwrap(store.keep(cameraPicture(CGSize(width: 800, height: 600))))
        store.deleteBoard(board.id)
        XCTAssertFalse(FileManager.default.fileExists(atPath: BoardFiles.url(board.id).path))
        XCTAssertTrue(store.boards.isEmpty)
    }

    func testDeletedRecipeStaysOnTheMenuByName() {
        let store = freshStore()
        let recipe = SavedRecipe(name: "Meatloaf", serves: "", time: "", ingredients: [], steps: [], notes: "")
        store.add(PlannedDish(name: recipe.name, recipeId: recipe.id), to: "2026-12-21")
        let dish = store.plan.dishes(on: "2026-12-21")[0]

        var renamed = recipe
        renamed.name = "Mom's meatloaf"
        XCTAssertEqual(DinnerFormat.name(dish, [renamed]), "Mom's meatloaf")
        XCTAssertEqual(DinnerFormat.name(dish, []), "Meatloaf")
    }

    func testSummaryAddsUpTheRecipesBehindADinner() {
        let roast = SavedRecipe(name: "Roast", serves: "", time: "1 hr 15 min", ingredients: [], steps: [], notes: "", calories: 500)
        let rice = SavedRecipe(name: "Rice", serves: "", time: "20 min", ingredients: [], steps: [], notes: "", calories: 200)
        let plate = [roast, rice].map { PlannedDish(name: $0.name, recipeId: $0.id) }
        XCTAssertEqual(DinnerFormat.summary(plate, [roast, rice]), ["1 hr 15 min", "700 cal"])
        XCTAssertEqual(DinnerFormat.summary(plate + [PlannedDish(name: "Salad")], [roast, rice]), ["1 hr 15 min", "700+ cal"])
        XCTAssertEqual(DinnerFormat.summary([PlannedDish(name: "Salad")], []), [])
    }

    func testFiltersUseHerOwnCategoryOverTheGuess() {
        let store = freshStore()
        let recipe = SavedRecipe(name: "Pie night", serves: "", time: "", ingredients: [], steps: [], notes: "", category: .mains)
        XCTAssertEqual(store.tray(recipes: [recipe], filter: .mine).map(\.name), ["Pie night"])
        XCTAssertTrue(store.tray(recipes: [recipe], filter: .kind(.mains)).contains { $0.name == "Pie night" })
        XCTAssertFalse(store.tray(recipes: [recipe], filter: .kind(.desserts)).contains { $0.name == "Pie night" })
    }

    func testOnlyRoomyDaysWelcomeADraggedDish() {
        let store = freshStore()
        store.add(PlannedDish(name: "Tacos"), to: "2026-12-21")
        XCTAssertFalse(store.canTake(on: "2026-12-21"), "nothing in hand")
        store.lift(.dish(PlannedDish(name: "tacos")))
        XCTAssertFalse(store.canTake(on: "2026-12-21"))
        XCTAssertTrue(store.canTake(on: "2026-12-22"))
        XCTAssertNotNil(store.takeDrop())
        XCTAssertNil(store.dragging)
    }

    /// Recipes saved by the version on her phone today have neither new field.
    func testOlderSavedRecipesStillOpen() throws {
        let old = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"Chili","serves":"4","time":"1 hr","ingredients":["beans"],"steps":[],"notes":"","savedAt":0}"#
        let recipe = try JSONDecoder().decode(SavedRecipe.self, from: Data(old.utf8))
        XCTAssertNil(recipe.calories)
        XCTAssertEqual(recipe.kind, .mains)
    }

    func testVisualizeStartsHiddenAndASwitchIsRemembered() {
        JSONStore.shared.remove(.hiddenFeatures)
        defer { JSONStore.shared.remove(.hiddenFeatures) }
        let theme = ThemeStore()
        XCTAssertEqual(theme.tabs, BloomTab.allCases)
        XCTAssertEqual(KitchenTab.allCases.filter { $0.isShown(theme) }, [.dinners, .recipe, .convert])
        theme.show(.visualize, true)
        theme.show(.music, false)
        let relaunched = ThemeStore()
        XCTAssertTrue(KitchenTab.visualize.isShown(relaunched))
        XCTAssertFalse(relaunched.tabs.contains(.music))
    }

    func testTonightLeadsAndMovesOnOvernight() throws {
        let store = freshStore()
        let key = { (d: Date) in DinnerCalendar.key(d) }
        XCTAssertEqual(store.shownDays.first.map(key), store.today)
        XCTAssertEqual(store.listedDays.count, 6, "tonight is on its card, not in the list too")
        XCTAssertTrue(store.isOnToday)

        store.step(-1)
        XCTAssertFalse(store.isOnToday)
        XCTAssertEqual(store.listedDays.count, 7)
        XCTAssertTrue(store.listedDays.allSatisfy { key($0) < store.today })

        // Left open overnight, on an old page, with a day half chosen.
        store.wait(on: store.today)
        let tomorrow = try XCTUnwrap(DinnerCalendar.current.date(byAdding: .day, value: 1, to: Date()))
        store.catchUpToToday(tomorrow)
        XCTAssertEqual(store.today, key(tomorrow))
        XCTAssertEqual(store.shownDays.first.map(key), key(tomorrow))
        XCTAssertNil(store.waiting)
    }

    func testADayWaitsForOneDishOnly() {
        let store = freshStore()
        store.wait(on: "2026-12-21")
        XCTAssertEqual(store.waiting, "2026-12-21")
        store.wait(on: "2026-12-21")
        XCTAssertNil(store.waiting, "the same tap undoes it")
        store.wait(on: "2026-12-21")
        store.mode = .month
        XCTAssertNil(store.waiting, "never left waiting on a day she can't see")
        store.wait(on: "2026-12-21")
        store.lift(.dish(PlannedDish(name: "Tacos")))
        XCTAssertNil(store.waiting)
    }

    func testTrayOffersWhatSheTypesOnce() {
        let store = freshStore()
        XCTAssertEqual(store.tray(recipes: [], query: "Pierogies").map(\.name), ["Pierogies"])
        XCTAssertEqual(store.tray(recipes: [], query: "tacos").map(\.name), ["Tacos"])
        XCTAssertEqual(store.tray(recipes: [], query: "taco").map(\.name), ["Tacos", "taco"], "what she has comes before a new name")
        XCTAssertEqual(store.tray(recipes: [], query: "salad").first?.name, "Salad")
        let names = store.tray(recipes: []).map { $0.name.lowercased() }
        XCTAssertEqual(names.count, Set(names).count)
    }
}

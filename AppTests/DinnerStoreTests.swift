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

    func testTrayOffersWhatSheTypesOnce() {
        let store = freshStore()
        XCTAssertEqual(store.tray(recipes: [], query: "Pierogies").map(\.name), ["Pierogies"])
        XCTAssertEqual(store.tray(recipes: [], query: "tacos").map(\.name), ["Tacos"])
        let names = store.tray(recipes: []).map { $0.name.lowercased() }
        XCTAssertEqual(names.count, Set(names).count)
    }
}

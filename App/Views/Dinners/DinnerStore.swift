import SwiftUI
import UniformTypeIdentifiers
import BloomCore

enum DinnerMode: String, CaseIterable {
    case week, month, board

    var label: String {
        switch self {
        case .week: return "Week"
        case .month: return "Month"
        case .board: return "Whiteboard"
        }
    }
}

/// What travels under her finger while she drags.
enum DinnerDrag: Codable, Transferable {
    case dish(PlannedDish)
    case dinner(day: String)

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .json)
    }
}

/// `.sheet(item:)` wants something Identifiable; a day is just its key.
struct DayRef: Identifiable, Equatable { let id: String }

enum PictureSource: String, Identifiable {
    case camera, library
    var id: String { rawValue }
}

@Observable
final class DinnerStore {
    private(set) var plan: DinnerPlan {
        didSet { JSONStore.shared.set(.dinners, plan) }
    }
    private(set) var boards: [Whiteboard] {
        didSet { JSONStore.shared.set(.whiteboards, boards) }
    }

    var mode: DinnerMode = .week
    /// Any date inside the week or month on screen.
    var anchor = Date()
    /// A dish she tapped in the tray; the next day she taps receives it.
    var picked: PlannedDish?

    // Presentation lives here, not in the views: RootView rebuilds its whole
    // subtree when the phone turns, and turning the phone sideways is exactly
    // what she'll do to photograph a whiteboard.
    var openDay: DayRef?
    var pictureSource: PictureSource?
    var openBoard: Whiteboard?
    private var justTaken: Whiteboard?

    /// Per day, so a second refusal elsewhere never re-shakes the first one.
    private(set) var refusals: [String: Int] = [:]
    private(set) var placements = 0
    private var lastSeenDay = DinnerCalendar.key(Date())

    init() {
        plan = JSONStore.shared.get(.dinners, as: DinnerPlan.self) ?? DinnerPlan()
        boards = JSONStore.shared.get(.whiteboards, as: [Whiteboard].self) ?? []
    }

    // MARK: Where she is

    var weekDays: [Date] { DinnerCalendar.week(of: anchor) }

    var isOnToday: Bool {
        DinnerCalendar.current.isDate(anchor, equalTo: Date(), toGranularity: mode == .month ? .month : .weekOfYear)
    }

    func step(_ by: Int) {
        let unit: Calendar.Component = mode == .month ? .month : .weekOfYear
        anchor = DinnerCalendar.current.date(byAdding: unit, value: by, to: anchor) ?? anchor
    }

    /// iOS can keep the app alive for days. Opening Dinners on a new day should
    /// show this week, not the one she last looked at.
    func catchUpToToday() {
        let today = DinnerCalendar.key(Date())
        guard today != lastSeenDay else { return }
        lastSeenDay = today
        anchor = Date()
    }

    // MARK: Dinners

    @discardableResult
    func add(_ dish: PlannedDish, to day: String) -> DinnerPlan.AddResult {
        let result = plan.add(dish, to: day)
        if result == .added {
            placements += 1
        } else {
            withAnimation(.linear(duration: 0.4)) { refusals[day, default: 0] += 1 }
            ToastCenter.shared.show(
                title: result == .full ? "That dinner is full" : "Already on the menu",
                message: result == .full ? "A dinner holds up to \(DinnerPlan.maxDishes) dishes."
                                         : "\(dish.name) is already in this dinner."
            )
        }
        return result
    }

    @discardableResult
    func move(from: String, to: String) -> DinnerPlan.MoveResult {
        let result = plan.move(from: from, to: to)
        if result != .unchanged {
            placements += 1
            ToastCenter.shared.show(
                title: result == .moved ? "Dinner moved" : "Dinners swapped",
                message: result == .moved ? "It's on \(DinnerFormat.day(to)) now."
                                          : "\(DinnerFormat.day(from)) and \(DinnerFormat.day(to)) traded places."
            )
        }
        return result
    }

    func remove(_ dish: PlannedDish, from day: String) { plan.remove(dish.id, from: day) }

    func clear(_ day: String) {
        guard !plan.dishes(on: day).isEmpty else { return }
        plan.clear(day)
        ToastCenter.shared.show(title: "Dinner cleared", message: "\(DinnerFormat.day(day)) is open again.")
    }

    /// Recent dishes, then her recipes, then starters. Each name once. Whatever
    /// she types comes first when it is something new.
    func tray(recipes: [SavedRecipe], query: String = "") -> [PlannedDish] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        var seen = Set<String>()
        var out: [PlannedDish] = []
        var all = plan.recent(6).map { PlannedDish(name: DinnerFormat.name($0, recipes), recipeId: $0.recipeId) }
        all += recipes.sorted { $0.savedAt > $1.savedAt }.map { PlannedDish(name: $0.name, recipeId: $0.id) }
        all += DishBook.ideas.map { PlannedDish(name: $0) }
        for dish in all where q.isEmpty || dish.name.localizedCaseInsensitiveContains(q) {
            if seen.insert(dish.name.lowercased()).inserted { out.append(dish) }
        }
        if !q.isEmpty, !seen.contains(q.lowercased()) { out.insert(PlannedDish(name: q), at: 0) }
        return out
    }

    // MARK: Whiteboards

    /// Newest first.
    var archive: [Whiteboard] { boards.sorted { $0.takenAt > $1.takenAt } }

    var boardsThisWeek: [Whiteboard] {
        let days = Set(weekDays.map { DinnerCalendar.key($0) })
        return archive.filter { days.contains($0.week) }
    }

    func board(_ id: Whiteboard.ID) -> Whiteboard? { boards.first { $0.id == id } }

    /// The picture is written before the entry, so the archive never lists a
    /// board whose picture didn't make it to disk.
    @discardableResult
    func keep(_ image: UIImage) -> Whiteboard? {
        let board = Whiteboard(week: DinnerCalendar.key(weekDays.first ?? anchor))
        do {
            try BoardFiles.save(image, id: board.id)
        } catch {
            ToastCenter.shared.show(title: "Couldn't save the picture",
                                    message: "Your phone may be out of space. Please try again.")
            return nil
        }
        boards.append(board)
        justTaken = board
        return board
    }

    /// Called once the camera has fully closed: two covers can't trade places
    /// in the same breath.
    func openJustTaken() {
        openBoard = justTaken
        justTaken = nil
    }

    func editBoxes(_ id: Whiteboard.ID, _ edit: (inout [BoardBox]) -> Void) {
        guard let i = boards.firstIndex(where: { $0.id == id }) else { return }
        edit(&boards[i].boxes)
    }

    func deleteBoard(_ id: Whiteboard.ID) {
        boards.removeAll { $0.id == id }
        BoardFiles.delete(id)
    }
}

enum DinnerFormat {
    static func day(_ key: String) -> String {
        DinnerCalendar.date(key)?.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()) ?? key
    }

    static func week(_ days: [Date]) -> String {
        guard let a = days.first, let b = days.last else { return "" }
        return a.formatted(.dateTime.month(.abbreviated).day()) + " \u{2013} "
            + b.formatted(.dateTime.month(.abbreviated).day())
    }

    /// A linked dish follows its recipe when she renames it.
    static func name(_ dish: PlannedDish, _ recipes: [SavedRecipe]) -> String {
        guard let id = dish.recipeId else { return dish.name }
        return recipes.first { $0.id == id }?.name ?? dish.name
    }
}

import SwiftUI
import BloomCore

enum DinnerMode: String, CaseIterable {
    case week, month, board

    /// Scroll target for a day. Week and month are both on screen while one
    /// fades into the other, so they can't share a name.
    func row(_ day: String) -> String { "\(rawValue)-\(day)" }
}

/// What is under her finger while she drags.
enum DinnerDrag: Equatable {
    case dish(PlannedDish)
    case dinner(day: String)
}

enum DishFilter: Hashable {
    case all, kind(DishCategory), mine

    static let choices: [DishFilter] = [.all] + DishCategory.allCases.map(DishFilter.kind) + [.mine]

    var label: String {
        switch self {
        case .all: return "All"
        case .kind(let kind): return kind.rawValue
        case .mine: return "My recipes"
        }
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

    var mode: DinnerMode = .week {
        // On a small phone today can sit behind the dishes; bring it out.
        didSet {
            guard mode != oldValue else { return }
            waiting = nil
            if isOnToday { showToday() }
        }
    }
    /// Any date inside the week or month on screen.
    var anchor = Date() { didSet { waiting = nil } }
    /// A dish she tapped in the tray; the next day she taps receives it.
    var picked: PlannedDish?
    /// The other way round: an empty day she tapped; the next dish goes there.
    private(set) var waiting: String?

    /// Held here rather than decoded from the drop, so a day can answer "yes" or
    /// "full" the moment she is over it. Drags never leave the app.
    private(set) var dragging: DinnerDrag?
    private var lastOver: String?
    /// The day KitchenView should bring on screen, with a counter so asking for
    /// the same day twice still scrolls.
    private(set) var reveal = Reveal()
    struct Reveal: Equatable { var day = ""; var count = 0 }

    // Presentation lives here, not in the views: RootView rebuilds its whole
    // subtree when the phone turns, and turning the phone sideways is exactly
    // what she'll do to photograph a whiteboard.
    var openDay: DayRef?
    var pictureSource: PictureSource?
    var openBoard: Whiteboard?
    private var justTaken: Whiteboard?
    /// A picture fresh from the camera opens ready for its checkboxes.
    var isNewBoard = false

    /// Per day, so a second refusal elsewhere never re-shakes the first one.
    private(set) var refusals: [String: Int] = [:]
    private(set) var placements = 0
    /// Counts finished drops, so each day can refresh what VoiceOver reads.
    var settled = 0
    /// Kept, not worked out on the fly, so the screen redraws when it changes.
    private(set) var today = DinnerCalendar.key(Date())

    init() {
        plan = JSONStore.shared.get(.dinners, as: DinnerPlan.self) ?? DinnerPlan()
        boards = JSONStore.shared.get(.whiteboards, as: [Whiteboard].self) ?? []
    }

    // MARK: Where she is

    /// The calendar week, for Month's headings and for filing whiteboards.
    var weekDays: [Date] { DinnerCalendar.week(of: anchor) }

    /// The seven days on the week page. On the first page today leads.
    var shownDays: [Date] {
        DinnerCalendar.sevenDays(holding: anchor, today: DinnerCalendar.date(today) ?? Date())
    }

    /// Tonight has its own card, so the list below starts with tomorrow.
    var listedDays: [Date] { shownDays.filter { DinnerCalendar.key($0) != today } }

    var isOnToday: Bool {
        mode == .week ? shownDays.contains { DinnerCalendar.key($0) == today }
            : DinnerCalendar.current.isDate(anchor, equalTo: Date(), toGranularity: mode == .month ? .month : .weekOfYear)
    }

    func step(_ by: Int) {
        let unit: Calendar.Component = mode == .month ? .month : .weekOfYear
        anchor = DinnerCalendar.current.date(byAdding: unit, value: by, to: anchor) ?? anchor
    }

    /// iOS can keep the app alive for days. Opening Dinners on a new day should
    /// show this week, not the one she last looked at, and tonight must never
    /// still be last night.
    func catchUpToToday(_ now: Date = Date()) {
        let day = DinnerCalendar.key(now)
        guard day != today else { return }
        today = day
        anchor = now
    }

    func showToday() {
        show(DinnerCalendar.key(Date()))
    }

    private func show(_ day: String) {
        reveal = Reveal(day: day, count: reveal.count + 1)
    }

    /// Straight to tonight, from anywhere in the app.
    func openThisWeek() {
        mode = .week
        anchor = Date()
        showToday()
    }

    // MARK: Dragging

    func lift(_ item: DinnerDrag) {
        dragging = item
        lastOver = nil
        picked = nil
        waiting = nil
    }

    /// Tapping the same day again changes her mind.
    func wait(on day: String?) {
        waiting = day == waiting ? nil : day
        if let waiting { show(waiting) }   // the dishes are about to slide up over it
    }

    func canTake(on day: String) -> Bool {
        switch dragging {
        case .dish(let dish)?:
            let dishes = plan.dishes(on: day)
            return dishes.count < DinnerPlan.maxDishes && !dishes.contains { $0.isSameDish(as: dish) }
        case .dinner?: return true
        case nil: return false
        }
    }

    /// Bring the next day along in the direction she's heading. Scrolling slides
    /// that day under her finger, which asks for the one after it, so holding at
    /// an edge walks through the whole week or month.
    func dragged(over day: String) {
        let cal = DinnerCalendar.current
        let step = mode == .month ? 7 : 1
        let up = lastOver.map { day < $0 } ?? false
        lastOver = day
        if let date = DinnerCalendar.date(day), let next = cal.date(byAdding: .day, value: up ? -step : step, to: date) {
            show(DinnerCalendar.key(next))
        }
    }

    func takeDrop() -> DinnerDrag? {
        defer { dragging = nil; lastOver = nil }
        return dragging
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

    /// Recent dishes, then her recipes, then starters. Each name once. A search
    /// leads with the exact name; a dish the app has never heard of goes last.
    func tray(recipes: [SavedRecipe], query: String = "", filter: DishFilter = .all) -> [PlannedDish] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        var seen = Set<String>()
        var out: [PlannedDish] = []
        var all = plan.recent(6).map { PlannedDish(name: DinnerFormat.name($0, recipes), recipeId: $0.recipeId) }
        all += recipes.sorted { $0.savedAt > $1.savedAt }.map { PlannedDish(name: $0.name, recipeId: $0.id) }
        all += DishBook.ideas.map { PlannedDish(name: $0) }
        let byId = Dictionary(recipes.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        all = all.filter { dish in
            let recipe = dish.recipeId.flatMap { byId[$0] }
            switch filter {
            case .all: return true
            case .mine: return recipe != nil
            case .kind(let kind): return (recipe?.kind ?? DishBook.category(for: dish.name)) == kind
            }
        }
        for dish in all where q.isEmpty || dish.name.localizedCaseInsensitiveContains(q) {
            if seen.insert(dish.name.lowercased()).inserted { out.append(dish) }
        }
        if let exact = out.firstIndex(where: { $0.name.lowercased() == q.lowercased() }) {
            out.insert(out.remove(at: exact), at: 0)
        } else if !q.isEmpty {
            out.append(PlannedDish(name: q))
        }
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
        isNewBoard = justTaken != nil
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

    static func weekday(_ key: String) -> String {
        DinnerCalendar.date(key)?.formatted(.dateTime.weekday(.wide)) ?? key
    }

    static func week(_ days: [Date]) -> String {
        guard let a = days.first, let b = days.last else { return "" }
        return a.formatted(.dateTime.month(.abbreviated).day()) + " \u{2013} "
            + b.formatted(.dateTime.month(.abbreviated).day())
    }

    /// Prep time is the longest dish, since they cook side by side. Calories add
    /// up; the "+" says some dish on the plate has none written down.
    static func summary(_ dishes: [PlannedDish], _ recipes: [SavedRecipe]) -> [String] {
        let linked = dishes.map { dish in recipes.first { $0.id == dish.recipeId } }
        var out: [String] = []
        if let longest = linked.compactMap({ $0.flatMap { DishBook.minutes($0.time) } }).max() {
            let h = longest / 60, m = longest % 60
            out.append([h > 0 ? "\(h) hr" : "", m > 0 ? "\(m) min" : ""].filter { !$0.isEmpty }.joined(separator: " "))
        }
        let known = linked.compactMap { $0?.calories }
        if !known.isEmpty {
            out.append("\(known.reduce(0, +))\(known.count < dishes.count ? "+" : "") cal")
        }
        return out
    }

    /// A linked dish follows its recipe when she renames it.
    static func name(_ dish: PlannedDish, _ recipes: [SavedRecipe]) -> String {
        guard let id = dish.recipeId else { return dish.name }
        return recipes.first { $0.id == id }?.name ?? dish.name
    }
}

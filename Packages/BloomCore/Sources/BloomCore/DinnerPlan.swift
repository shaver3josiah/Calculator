import Foundation

/// One dish on one dinner. The name is a snapshot on purpose: deleting a recipe
/// from My Recipes must not blank out dinners she already planned.
public struct PlannedDish: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var recipeId: UUID?

    public init(id: UUID = UUID(), name: String, recipeId: UUID? = nil) {
        self.id = id
        self.name = name
        self.recipeId = recipeId
    }

    public func isSameDish(as other: PlannedDish) -> Bool {
        if let recipeId, recipeId == other.recipeId { return true }
        return name.lowercased() == other.name.lowercased()
    }
}

/// One dinner per day, one to three dishes each. Days are "yyyy-MM-dd" keys;
/// a day with nothing planned is simply absent.
public struct DinnerPlan: Codable, Equatable, Sendable {
    public static let maxDishes = 3

    public enum AddResult: Equatable, Sendable { case added, full, duplicate }
    public enum MoveResult: Equatable, Sendable { case moved, swapped, unchanged }

    public private(set) var days: [String: [PlannedDish]] = [:]

    public init() {}

    public func dishes(on day: String) -> [PlannedDish] { days[day] ?? [] }

    public mutating func add(_ dish: PlannedDish, to day: String) -> AddResult {
        var list = dishes(on: day)
        if list.contains(where: { $0.isSameDish(as: dish) }) { return .duplicate }
        guard list.count < Self.maxDishes else { return .full }
        // Fresh id: the same tray dish can land on many days.
        list.append(PlannedDish(name: dish.name, recipeId: dish.recipeId))
        days[day] = list
        return .added
    }

    public mutating func remove(_ dishId: UUID, from day: String) {
        let left = dishes(on: day).filter { $0.id != dishId }
        days[day] = left.isEmpty ? nil : left
    }

    public mutating func clear(_ day: String) { days[day] = nil }

    /// Onto a planned day the two dinners swap; they never merge.
    public mutating func move(from: String, to: String) -> MoveResult {
        guard from != to, let moving = days[from] else { return .unchanged }
        let displaced = days[to]
        days[to] = moving
        days[from] = displaced
        return displaced == nil ? .moved : .swapped
    }

    /// What she has cooked with lately, latest day first, no repeats.
    public func recent(_ limit: Int) -> [PlannedDish] {
        var out: [PlannedDish] = []
        for day in days.keys.sorted(by: >) {
            for dish in dishes(on: day) where !out.contains(where: { $0.isSameDish(as: dish) }) {
                out.append(dish)
                if out.count == limit { return out }
            }
        }
        return out
    }
}

public enum DinnerCalendar {
    /// Always Gregorian so stored keys never change meaning, but the week starts
    /// on whichever day her phone says it does.
    public static var current: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = Calendar.current.firstWeekday
        return cal
    }

    public static func key(_ date: Date, _ cal: Calendar = current) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    public static func date(_ key: String, _ cal: Calendar = current) -> Date? {
        let p = key.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }

    /// The seven days of the week holding `date`.
    public static func week(of date: Date, _ cal: Calendar = current) -> [Date] {
        guard let start = cal.dateInterval(of: .weekOfYear, for: date)?.start else { return [] }
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
    }

    /// Seven days at a time counted from today, so tonight always leads and the
    /// days ahead follow it, even on the last day of a calendar week.
    public static func sevenDays(holding date: Date, today: Date, _ cal: Calendar = current) -> [Date] {
        let start = cal.startOfDay(for: today)
        let away = cal.dateComponents([.day], from: start, to: cal.startOfDay(for: date)).day ?? 0
        let first = Int((Double(away) / 7).rounded(.down)) * 7
        return (first..<first + 7).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
    }

    /// Every day of the month, led by nils so the 1st sits under its weekday.
    public static func monthGrid(of date: Date, _ cal: Calendar = current) -> [Date?] {
        guard let start = cal.dateInterval(of: .month, for: date)?.start,
              let count = cal.range(of: .day, in: .month, for: date)?.count else { return [] }
        let lead = (cal.component(.weekday, from: start) - cal.firstWeekday + 7) % 7
        var grid = [Date?](repeating: nil, count: lead)
        for i in 0..<count { grid.append(cal.date(byAdding: .day, value: i, to: start)) }
        return grid
    }
}

public enum DishCategory: String, CaseIterable, Codable, Sendable {
    case mains = "Mains", sides = "Sides", salads = "Salads", desserts = "Desserts", drinks = "Drinks"
}

public enum DishBook {
    /// Starters, so the tray is never empty before she has saved a recipe.
    public static let ideas = [
        "Tacos", "Spaghetti", "Pizza", "Roast chicken", "Burgers", "Chili", "Salmon",
        "Stir fry", "Soup", "Mac and cheese", "Salad", "Rice", "Green beans",
        "Garlic bread", "Mashed potatoes", "Breakfast for dinner", "Leftovers", "Eating out",
        "Caesar salad", "Coleslaw", "Brownies", "Apple pie", "Ice cream", "Lemonade", "Iced tea"
    ]

    // Order matters: the first hit wins, so the dish ("taco") outranks what is
    // in it ("chicken").
    private static let icons: [(String, String)] = [
        ("leftover", "🥡"), ("eating out", "🍽️"), ("breakfast", "🥞"), ("pancake", "🥞"), ("waffle", "🧇"),
        ("taco", "🌮"), ("burrito", "🌯"), ("enchilada", "🌯"), ("fajita", "🌯"), ("quesadilla", "🫓"),
        ("pizza", "🍕"), ("burger", "🍔"), ("hamburger", "🍔"), ("cheeseburger", "🍔"), ("hot dog", "🌭"),
        ("sandwich", "🥪"), ("sub", "🥪"), ("wrap", "🌯"), ("sushi", "🍣"), ("ramen", "🍜"), ("noodle", "🍜"),
        ("stir fry", "🥘"), ("casserole", "🥘"), ("curry", "🍛"), ("chili", "🌶️"), ("soup", "🍲"), ("stew", "🍲"),
        ("spaghetti", "🍝"), ("pasta", "🍝"), ("lasagna", "🍝"), ("ziti", "🍝"), ("alfredo", "🍝"),
        ("mac ", "🧀"), ("pie", "🥧"), ("quiche", "🥧"), ("salad", "🥗"), ("cake", "🍰"), ("cookie", "🍪"),
        ("brownie", "🍫"), ("ice cream", "🍨"), ("bread", "🍞"), ("roll", "🥖"), ("biscuit", "🥐"),
        ("steak", "🥩"), ("beef", "🥩"), ("pork", "🥓"), ("bacon", "🥓"), ("ham", "🍖"),
        ("meat", "🍖"), ("rib", "🍖"), ("chicken", "🍗"), ("turkey", "🦃"), ("salmon", "🐟"), ("fish", "🐟"),
        ("tuna", "🐟"), ("shrimp", "🍤"), ("eggplant", "🍆"), ("egg", "🍳"), ("rice", "🍚"), ("fries", "🍟"),
        ("sweet potato", "🍠"), ("potato", "🥔"), ("mashed", "🥔"), ("corn", "🌽"), ("green bean", "🫛"), ("bean", "🫘"),
        ("peas", "🫛"), ("broccoli", "🥦"), ("carrot", "🥕"), ("mushroom", "🍄"),
        ("cheese", "🧀"), ("fruit", "🍓"), ("apple", "🍎"), ("lemonade", "🍋"), ("tea", "🍵"),
        ("nacho", "🧀"), ("coleslaw", "🥗"), ("roast", "🍖")
    ]

    /// A little picture for any dish name, so she never has to pick one.
    /// Keys match from the start of a word: "tea" must not find "steak".
    public static func icon(for name: String) -> String {
        let hay = words(name)
        return icons.first { hay.contains(" " + $0.0) }?.1 ?? "🍽️"
    }

    private static func words(_ name: String) -> String {
        " " + name.lowercased().split { !$0.isLetter }.joined(separator: " ") + " "
    }

    // Checked top to bottom. A named main ("chicken and rice") beats its sides.
    private static let kinds: [(DishCategory, [String])] = [
        (.mains, ["pot pie", "shepherd", "pancake", "crab cake", "tea sandwich"]),
        (.desserts, ["cake", "cheesecake", "cupcake", "cookie", "brownie", "pie", "ice cream", "pudding",
                     "cobbler", "fudge", "sundae", "donut", "cinnamon roll"]),
        (.drinks, ["lemonade", "tea ", "coffee", "smoothie", "cocoa", "hot chocolate", "punch", "milkshake", "cider"]),
        (.salads, ["salad", "coleslaw", "slaw"]),
        (.mains, ["chicken", "beef", "steak", "pork", "ham", "turkey", "salmon", "fish", "tuna", "shrimp", "sausage",
                  "meat", "taco", "burrito", "chili", "soup", "stew", "casserole", "fried rice", "loaded potato"]),
        (.sides, ["rice", "bean", "green bean", "potato", "sweet potato", "mashed", "fries", "bread", "garlic bread",
                  "cornbread", "roll", "biscuit", "corn ", "broccoli", "carrot", "peas", "asparagus", "applesauce"])
    ]

    /// A good guess from the name. She can overrule it on any saved recipe.
    public static func category(for name: String) -> DishCategory {
        let hay = words(name)
        return kinds.first { $0.1.contains { hay.contains(" " + $0) } }?.0 ?? .mains
    }

    /// Reads the time she typed: "45 min", "1 hr 15 min", "1 1/2 hours", "90".
    /// A range counts as its longer end. Nil when there is no number in it.
    public static func minutes(_ text: String) -> Int? {
        var s = text.lowercased()
        for (a, b) in [(" 1/2", ".5"), (" ½", ".5"), ("1/2", "0.5"), ("½", ".5")] {
            s = s.replacingOccurrences(of: a, with: b)
        }
        var total = 0.0, waiting: Double?, found = false
        var number = ""
        func close() { if let n = Double(number) { waiting = n; found = true }; number = "" }
        for ch in s + " " {
            if ch.isASCII, ch.isNumber || ch == "." { number.append(ch); continue }
            close()
            if let n = waiting, ch.isLetter {
                total += ch == "h" ? n * 60 : ch == "d" ? n * 1440 : n
                waiting = nil
            }
        }
        total += waiting ?? 0
        return found && total > 0 && total < 100_000 ? Int(total.rounded()) : nil
    }
}

/// A checkbox she tapped onto a picture. x and y are 0...1 of the picture, so
/// it stays put at any size or zoom.
public struct BoardBox: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var x: Double
    public var y: Double
    public var checked: Bool
    /// Where the line of writing ends, when the app found this line itself.
    /// Optional so boxes saved before this still open.
    public var right: Double?
    /// 1 is Sunday, like Calendar.
    public var day: Int?

    public init(id: UUID = UUID(), x: Double, y: Double, checked: Bool = false, right: Double? = nil, day: Int? = nil) {
        self.id = id
        self.x = min(max(x, 0), 1)
        self.y = min(max(y, 0), 1)
        self.checked = checked
        self.right = right
        self.day = day
    }
}

/// One photographed whiteboard. The picture itself is a file named by `id`.
public struct Whiteboard: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    /// Any day key inside the week this menu is for.
    public var week: String
    public var takenAt: Date
    public var boxes: [BoardBox]

    public init(id: UUID = UUID(), week: String, takenAt: Date = Date(), boxes: [BoardBox] = []) {
        self.id = id
        self.week = week
        self.takenAt = takenAt
        self.boxes = boxes
    }

    public var doneCount: Int { boxes.filter(\.checked).count }
}

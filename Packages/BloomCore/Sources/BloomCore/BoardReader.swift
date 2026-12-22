import Foundation

/// A piece of writing found on the picture. 0…1 coordinates, top-left origin.
public struct BoardText: Equatable, Sendable {
    public var text: String
    public var minX, maxX, minY, maxY: Double

    public init(_ text: String, minX: Double, maxX: Double, minY: Double, maxY: Double) {
        self.text = text
        self.minX = minX
        self.maxX = maxX
        self.minY = minY
        self.maxY = maxY
    }

    var midY: Double { (minY + maxY) / 2 }
    var height: Double { maxY - minY }
}

/// Decides where the checkboxes go. Only the day names have to be legible: the
/// dinners themselves can be any scrawl.
public enum BoardReader {
    /// One box per line of the menu, top to bottom. Day names win when there are
    /// enough of them, which also covers menus laid out in columns; otherwise
    /// every line of writing that isn't a title.
    public static func boxes(for found: [BoardText]) -> [BoardBox] {
        let texts = found.filter { $0.text.contains(where: \.isLetter) }
        var days: [Int: BoardText] = [:]
        for t in texts.sorted(by: { $0.minY < $1.minY }) {
            if let day = weekday(t.text), days[day] == nil { days[day] = t }
        }
        if days.count >= 3 {
            let anchors = days.map { (day: Int?.some($0.key), text: $0.value) }
            return place(anchors, among: texts)
        }
        return place(lines(texts).map { (day: Int?.none, text: $0) }, among: texts)
    }

    /// The box whose line she tapped, so the dinner itself is the button.
    public static func box(at x: Double, _ y: Double, in boxes: [BoardBox]) -> BoardBox? {
        let reach = spacing(boxes) / 2
        return boxes
            .filter { box in
                guard let right = box.right else { return false }
                return x >= box.x - 0.04 && x <= right + 0.02 && abs(box.y - y) <= reach
            }
            .min { abs($0.y - y) < abs($1.y - y) }
    }

    /// The tightest gap between lines, so boxes and tap areas never overlap.
    public static func spacing(_ boxes: [BoardBox]) -> Double {
        var gap = 0.12
        for (i, a) in boxes.enumerated() {
            for b in boxes[(i + 1)...] where abs(a.x - b.x) < 0.08 && abs(a.y - b.y) > 0.005 {
                gap = min(gap, abs(a.y - b.y))
            }
        }
        return gap
    }

    /// 1 is Sunday, like Calendar. Reads the first word only.
    public static func weekday(_ text: String) -> Int? {
        let word = String(text.lowercased().drop { !$0.isLetter }.prefix { $0.isLetter })
        let short: [[String]] = [["sun"], ["mon"], ["tue", "tues"], ["wed", "weds"],
                                 ["thu", "thur", "thurs"], ["fri"], ["sat"]]
        if let i = short.firstIndex(where: { $0.contains(word) }) { return i + 1 }
        guard word.count >= 5, !word.hasPrefix("sundae") else { return nil }
        let full = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
        return full.firstIndex { slips(word, $0) <= 1 }.map { $0 + 1 }
    }

    /// Edit distance: one misread letter still counts as the day.
    private static func slips(_ a: String, _ b: String) -> Int {
        let b = Array(b)
        var row = Array(0...b.count)
        for (i, ca) in a.enumerated() {
            var diagonal = row[0]
            row[0] = i + 1
            for (j, cb) in b.enumerated() {
                let next = min(row[j] + 1, row[j + 1] + 1, diagonal + (ca == cb ? 0 : 1))
                diagonal = row[j + 1]
                row[j + 1] = next
            }
        }
        return row[b.count]
    }

    private static func lines(_ texts: [BoardText]) -> [BoardText] {
        var rows: [BoardText] = []
        for t in texts.sorted(by: { $0.midY < $1.midY }) {
            if let i = rows.indices.last, abs(rows[i].midY - t.midY) < 0.6 * max(rows[i].height, t.height) {
                // Keep the leftmost piece: the box belongs at the start of the line.
                if t.minX < rows[i].minX { rows[i] = t }
            } else {
                rows.append(t)
            }
        }
        let typical = rows.map(\.height).sorted()[safe: rows.count / 2] ?? 0
        return Array(rows.filter {
            $0.height < typical * 1.6 && !$0.text.lowercased().contains("menu")
        }.prefix(14))
    }

    private static func place(_ anchors: [(day: Int?, text: BoardText)], among texts: [BoardText]) -> [BoardBox] {
        let left: Double = anchors.map { $0.text.minX }.min() ?? 0
        // One tidy column when the writing starts at about the same place.
        let aligned = anchors.allSatisfy { $0.text.minX - left < 0.12 }
        var boxes: [BoardBox] = []
        for (day, t) in anchors {
            var nextColumn = 1.0
            for other in anchors where other.text.minX > t.minX + 0.12 && abs(other.text.midY - t.midY) < t.height {
                nextColumn = min(nextColumn, other.text.minX)
            }
            var right = t.maxX
            for other in texts where other.minX >= t.minX && other.minX < nextColumn {
                if abs(other.midY - t.midY) < 0.6 * t.height { right = max(right, other.maxX) }
            }
            let start: Double = aligned ? left : t.minX
            boxes.append(BoardBox(x: max(start - 0.05, 0.04), y: t.midY, right: min(right, nextColumn), day: day))
        }
        return boxes.sorted { a, b in a.y == b.y ? a.x < b.x : a.y < b.y }
    }
}

private extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

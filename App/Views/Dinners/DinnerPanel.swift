import SwiftUI
import UniformTypeIdentifiers
import BloomCore

/// Kitchen > Dinners. Tonight on top, the days ahead below. One idea to learn: tap
/// a day and a dish, in either order. Holding and dragging does the same thing, and pinching flips week and month, but nothing
/// here needs a gesture.
struct DinnerPanel: View {
    @Environment(ThemeStore.self) private var theme
    @Environment(SoundStore.self) private var sound
    @Environment(DinnerStore.self) private var dinners
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 10) {
            if dinners.mode == .week && dinners.isOnToday { TonightCard() }

            header

            switch dinners.mode {
            case .week:
                WeekMenu().transition(zoom(from: 1.06))
            case .month:
                MonthMenu().transition(zoom(from: 0.94))
            case .board:
                BoardPanel().transition(.opacity)
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: dinners.placements) { _, _ in sound.hapticsEnabled }
        .sensoryFeedback(.error, trigger: dinners.refusals) { _, _ in sound.hapticsEnabled }
        .onAppear { dinners.catchUpToToday() }
        // Midnight, also when it passed while the app was asleep.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            dinners.catchUpToToday()
        }
    }

    private func zoom(from scale: CGFloat) -> AnyTransition {
        guard theme.motionEnabled, !reduceMotion else { return .opacity }
        return .scale(scale: scale, anchor: .top).combined(with: .opacity)
    }

    /// Week is home. Month and the whiteboard are lights: tap on, tap off.
    private func light(_ mode: DinnerMode, _ symbol: String, _ caption: String, label: String) -> some View {
        let on = dinners.mode == mode
        return Button {
            sound.play("modeswitch")
            glide { dinners.mode = on ? .week : mode }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).frame(height: 17)
                Text(caption).font(bloomBody(10, weight: .semibold))
            }
            .foregroundStyle(on ? .white : theme.color("deep"))
            .frame(width: 46, height: 44)
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(theme.color(on ? "primaryStrong" : "surfaceSoft")))
        }
        .buttonStyle(TactilePressStyle(cornerRadius: 13))
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func glide(_ change: () -> Void) {
        if theme.motionEnabled && !reduceMotion {
            withAnimation(BloomMotion.glide, change)
        } else {
            change()
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            arrow("chevron.left", dinners.mode == .month ? "Previous month" : "Previous week") { dinners.step(-1) }
            VStack(spacing: 2) {
                Text(dinners.mode == .month
                     ? dinners.anchor.formatted(.dateTime.month(.wide).year())
                     : DinnerFormat.week(dinners.mode == .week ? dinners.shownDays : dinners.weekDays))
                    .font(bloomNumber(21, weight: .semibold))
                    .foregroundStyle(theme.color("deep"))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .contentTransition(.opacity)
                if dinners.isOnToday {
                    Text(dinners.mode == .month ? "This month" : "This week")
                        .foregroundStyle(theme.color("muted"))
                } else {
                    Text("Back to today")
                        .foregroundStyle(theme.color("deep"))
                }
            }
            .font(bloomBody(12, weight: .semibold))
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
            .onTapGesture { glide { dinners.anchor = Date() } }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(dinners.isOnToday ? [] : .isButton)
            arrow("chevron.right", dinners.mode == .month ? "Next month" : "Next week") { dinners.step(1) }
            light(.month, "calendar", "Month", label: "Month")
            if theme.shows(.whiteboard) {
                light(.board, Feature.whiteboard.symbol, "Board", label: "Whiteboard")
            }
        }
    }

    private func arrow(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button { glide(action) } label: {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(theme.color("primaryStrong"))
                .frame(width: 36, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(TactilePressStyle(cornerRadius: 22))
        .accessibilityLabel(label)
    }
}

// MARK: - Days

/// Everything a day does, in either view: tap, take a drop, be picked up, light
/// up when it can take what she's holding, and shake its head when it can't.
private struct DaySlot: ViewModifier {
    @Environment(ThemeStore.self) private var theme
    @Environment(SoundStore.self) private var sound
    @Environment(DinnerStore.self) private var dinners
    @Environment(KitchenStore.self) private var kitchen
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let day: String
    /// What a tap on the day box at the front of a week row does.
    var onDayBox: (() -> Void)?
    @State private var targeted = false

    func body(content: Content) -> some View {
        let dishes = dinners.plan.dishes(on: day)
        let welcome = dinners.canTake(on: day)
        content
            .background {
                if dinners.waiting == day {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(theme.color("surfaceSoft"))
                        .strokeBorder(theme.color("primaryStrong"), lineWidth: 1.5)
                } else if targeted {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(theme.color(welcome ? "surfaceSoft" : "surface"))
                        .strokeBorder(welcome ? theme.color("primaryStrong") : theme.color("muted"),
                                      style: StrokeStyle(lineWidth: 1.5, dash: welcome ? [] : [5, 4]))
                }
            }
            .scaleEffect(targeted && welcome && !reduceMotion ? 1.02 : 1)
            .overlay {
                if !dishes.isEmpty {
                    LeftOfFingerDrag(icon: DishBook.icon(for: dishes[0].name),
                                     name: dishes.map { DinnerFormat.name($0, kitchen.savedRecipes) }.joined(separator: ", ")) {
                        dinners.lift(.dinner(day: day))
                    }
                    .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
            .modifier(Shake(turns: reduceMotion ? 0 : CGFloat(dinners.refusals[day, default: 0])))
            // By place, not a tap of its own: the drag layer lies over the box.
            .onTapGesture { point in
                if let onDayBox, dinners.picked == nil, point.x < WeekMenu.boxEdge { onDayBox() } else { tap() }
            }
            .onDrop(of: [.plainText], delegate: DayDrop(day: day, dinners: dinners, targeted: $targeted, take: drop))
            .accessibilityHidden(true)
            // What VoiceOver reads, made afresh after each drop: SwiftUI can miss a
            // change made during a drag, and the day would go on naming its old dinner.
            .background {
                Color.clear
                    .accessibilityElement()
                    .accessibilityLabel(DinnerFormat.day(day) + ", "
                                        + (dishes.isEmpty ? "nothing planned" : dishes.map(\.name).joined(separator: ", ")))
                    .accessibilityValue(DinnerFormat.summary(dishes, kitchen.savedRecipes).joined(separator: ", "))
                    .accessibilityAddTraits(dinners.waiting == day ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { tap() }
                    .id(dinners.settled)
                    .transition(.identity)
            }
    }

    private func tap() {
        guard let dish = dinners.picked else {
            // Nothing there to look at yet, so go straight to choosing.
            if dinners.plan.dishes(on: day).isEmpty {
                sound.play("memory")
                withAnimation(BloomMotion.springSoft) { dinners.wait(on: day) }
            } else {
                dinners.wait(on: nil)
                dinners.openDay = DayRef(id: day)
            }
            return
        }
        // A refused dish stays in hand so she can just tap another day.
        if place(dish) { withAnimation(BloomMotion.springSoft) { dinners.picked = nil } }
    }

    private func drop(_ item: DinnerDrag) {
        switch item {
        case .dish(let dish):
            _ = place(dish)
        case .dinner(let from):
            let result = withAnimation(BloomMotion.springSoft) { dinners.move(from: from, to: day) }
            if result != .unchanged { sound.play("success") }
        }
    }

    private func place(_ dish: PlannedDish) -> Bool {
        let result = withAnimation(BloomMotion.springSoft) { dinners.add(dish, to: day) }
        sound.play(result == .added ? "success" : "error")
        return result == .added
    }
}

private struct DayDrop: DropDelegate {
    let day: String
    let dinners: DinnerStore
    @Binding var targeted: Bool
    let take: (DinnerDrag) -> Void

    func validateDrop(info: DropInfo) -> Bool { dinners.dragging != nil }

    func dropEntered(info: DropInfo) {
        withAnimation(.easeOut(duration: 0.15)) { targeted = true }
        dinners.dragged(over: day)
    }

    func dropExited(info: DropInfo) {
        withAnimation(.easeOut(duration: 0.15)) { targeted = false }
    }

    /// Never "forbidden", even on a full day: iOS would swallow the drop and she
    /// would get no shake and no reason.
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        let welcome = dinners.canTake(on: day)
        targeted = false
        guard let item = dinners.takeDrop() else { return false }
        take(item)
        // Once the drop has finished animating.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { dinners.settled += 1 }
        return welcome
    }
}

private struct Shake: GeometryEffect {
    var turns: CGFloat
    var animatableData: CGFloat {
        get { turns }
        set { turns = newValue }
    }
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 7 * sin(turns * .pi * 6), y: 0))
    }
}

/// What she opens the app to find out.
private struct TonightCard: View {
    @Environment(ThemeStore.self) private var theme
    @Environment(DinnerStore.self) private var dinners
    @Environment(KitchenStore.self) private var kitchen

    var body: some View {
        let dishes = dinners.plan.dishes(on: dinners.today)
        let names = dishes.map { DinnerFormat.name($0, kitchen.savedRecipes) }.joined(separator: ", ")
        let summary = DinnerFormat.summary(dishes, kitchen.savedRecipes).joined(separator: " \u{00B7} ")
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Tonight, " + DinnerFormat.weekday(dinners.today))
                    .font(bloomBody(13, weight: .semibold))
                    .foregroundStyle(theme.color("muted"))
                Text(!dishes.isEmpty ? names : dinners.waiting == dinners.today ? "Pick a dish below"
                     : dinners.picked != nil ? "Put it here" : "What's for dinner?")
                    .font(bloomNumber(26, weight: .semibold))
                    .foregroundStyle(theme.color("deep"))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                if !summary.isEmpty {
                    Text(summary)
                        .font(bloomBody(13, weight: .semibold))
                        .foregroundStyle(theme.color("muted"))
                }
            }
            Spacer(minLength: 0)
            Text(dishes.first.map { DishBook.icon(for: $0.name) } ?? "\u{1F37D}\u{FE0F}").font(.system(size: 40))
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 84)
        .modifier(DaySlot(day: dinners.today))
        .background(RoundedRectangle(cornerRadius: theme.radius, style: .continuous).fill(theme.color("surfaceSoft")))
        .id(DinnerMode.week.row(dinners.today))
    }
}

/// The days ahead as a written menu: one card, a line each, like the whiteboard.
/// A tap on a day's box shows its date, another puts it away.
private struct WeekMenu: View {
    @Environment(ThemeStore.self) private var theme
    @Environment(DinnerStore.self) private var dinners
    @Environment(KitchenStore.self) private var kitchen
    @State private var dateShown: String?

    /// Where the day box ends and the dinner begins.
    static let boxEdge: CGFloat = 55

    var body: some View {
        Card(padding: 8) {
            VStack(spacing: 0) {
                ForEach(dinners.listedDays, id: \.self) { date in
                    row(date)
                    if date != dinners.listedDays.last {
                        Rectangle()
                            .fill(theme.color("line").opacity(0.6))
                            .frame(height: 1)
                            .padding(.leading, 62)
                    }
                }
            }
        }
    }

    private func row(_ date: Date) -> some View {
        let day = DinnerCalendar.key(date)
        let dishes = dinners.plan.dishes(on: day)
        let isPast = day < dinners.today
        return HStack(spacing: 14) {
            VStack(spacing: 1) {
                Text(date.formatted(.dateTime.weekday(.abbreviated)))
                    .font(bloomBody(dateShown == day ? 10 : 13, weight: .bold))
                    .textCase(.uppercase)
                if dateShown == day {
                    Text(date.formatted(.dateTime.day()))
                        .font(bloomNumber(19, weight: .semibold))
                        .transition(.opacity)
                }
            }
            .foregroundStyle(theme.color(isPast ? "muted" : "deep"))
            .frame(width: 42, height: 42)

            if dishes.isEmpty {
                let chosen = dinners.waiting == day
                let waiting = dinners.picked != nil || chosen
                if isPast && !waiting {
                    Text("\u{2013}").frame(width: 20).foregroundStyle(theme.color("muted"))
                } else {
                    HStack(spacing: 8) {
                        Image(systemName: "plus").font(.system(size: 11, weight: .bold)).frame(width: 20)
                        Text(chosen ? "Pick a dish below" : waiting ? "Put it here" : "Add dinner")
                            .font(bloomBody(14, weight: waiting ? .semibold : .regular))
                    }
                    .foregroundStyle(theme.color(waiting ? "deep" : "muted"))
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(dishes) { dish in
                        HStack(spacing: 8) {
                            Text(DishBook.icon(for: dish.name)).font(.system(size: 16)).frame(width: 20)
                                .opacity(isPast ? 0.6 : 1)
                            Text(DinnerFormat.name(dish, kitchen.savedRecipes))
                                .font(bloomBody(15, weight: .semibold))
                                .foregroundStyle(theme.color(isPast ? "muted" : "text"))
                                .lineLimit(1)
                        }
                        .transition(.scale(scale: 0.8, anchor: .leading).combined(with: .opacity))
                    }
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 2) {
                ForEach(DinnerFormat.summary(dishes, kitchen.savedRecipes), id: \.self) { Text($0) }
            }
            .font(bloomBody(11, weight: .semibold))
            .foregroundStyle(theme.color("muted"))
            .lineLimit(1)
            .fixedSize()
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
        .modifier(DaySlot(day: day) {
            withAnimation(BloomMotion.springSoft) { dateShown = dateShown == day ? nil : day }
        })
        .id(DinnerMode.week.row(day))
    }
}

private struct MonthMenu: View {
    @Environment(ThemeStore.self) private var theme
    @Environment(DinnerStore.self) private var dinners

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 3), count: 7)

    var body: some View {
        Card(padding: 10) {
            LazyVGrid(columns: columns, spacing: 3) {
                ForEach(dinners.weekDays, id: \.self) { date in
                    Text(date.formatted(.dateTime.weekday(.narrow)))
                        .font(bloomBody(11, weight: .bold))
                        .foregroundStyle(theme.color("muted"))
                        .accessibilityHidden(true)
                }
                ForEach(Array(DinnerCalendar.monthGrid(of: dinners.anchor).enumerated()), id: \.offset) { _, date in
                    if let date { cell(date) } else { Color.clear }
                }
            }
        }
    }

    private func cell(_ date: Date) -> some View {
        let day = DinnerCalendar.key(date)
        let dishes = dinners.plan.dishes(on: day)
        let isToday = day == dinners.today
        let isPast = day < dinners.today
        return VStack(spacing: 2) {
            Text(date.formatted(.dateTime.day()))
                .font(bloomNumber(14, weight: .semibold))
                .foregroundStyle(isToday ? .white : theme.color(isPast ? "muted" : "deep"))
                .frame(width: 24, height: 24)
                .background(Circle().fill(isToday ? theme.color("primaryStrong") : .clear))
            Text(dishes.map { DishBook.icon(for: $0.name) }.joined())
                .font(.system(size: 13))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(height: 16)
        }
        .frame(maxWidth: .infinity, minHeight: 48)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(dishes.isEmpty ? .clear : theme.color("surface2")))
        .modifier(DaySlot(day: day))
        .id(DinnerMode.month.row(day))
    }
}

// MARK: - Dishes

/// One box that both finds a dish and makes a new one, with a quiet filter.
struct DishFinder: View {
    @Environment(ThemeStore.self) private var theme
    let prompt: String
    @Binding var query: String
    @Binding var filter: DishFilter
    /// Ready for the next dish after return; an empty box and return is "I'm done".
    var staysOpen = false
    var onTyping: (Bool) -> Void = { _ in }
    let onSubmit: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(theme.color("muted"))
                .accessibilityHidden(true)
            TextField(prompt, text: $query, prompt: Text(prompt).foregroundStyle(theme.color("muted")))
                .font(bloomBody(16))
                .foregroundStyle(theme.color("text"))
                .submitLabel(.done)
                .focused($focused)
                .frame(minHeight: 44)
                .onSubmit {
                    let hadText = !query.trimmingCharacters(in: .whitespaces).isEmpty
                    onSubmit()
                    if hadText, staysOpen { focused = true }
                }
                .onChange(of: focused) { _, now in onTyping(now) }
            if focused || !query.isEmpty {
                Button {
                    query = ""
                    focused = false
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(theme.color("muted"))
                        .frame(width: 36, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
            Menu {
                Picker("Show", selection: $filter) {
                    ForEach(DishFilter.choices, id: \.self) { Text($0.label).tag($0) }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(filter.label)
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
                }
                .font(bloomBody(13, weight: .semibold))
                .foregroundStyle(theme.color("deep"))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Show \(filter.label)")
        }
        .padding(.horizontal, 14)
        .background(Capsule().fill(theme.color("surfaceSoft")))
    }
}

/// The strip of dishes she can tap or pick up.
struct DishPills: View {
    @Environment(ThemeStore.self) private var theme
    @Environment(DinnerStore.self) private var dinners
    let dishes: [PlannedDish]
    var picked: PlannedDish?
    let onTap: (PlannedDish) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if dishes.isEmpty {
                    Text("Save a recipe and it will show up here")
                        .font(bloomBody(14))
                        .foregroundStyle(theme.color("muted"))
                        .frame(height: 44)
                }
                ForEach(dishes, id: \.name) { dish in
                    let isPicked = picked?.isSameDish(as: dish) == true
                    DishPill(icon: DishBook.icon(for: dish.name), name: dish.name, lit: isPicked)
                        .overlay {
                            LeftOfFingerDrag(icon: DishBook.icon(for: dish.name), name: dish.name) {
                                dinners.lift(.dish(dish))
                            }
                            .accessibilityHidden(true)
                        }
                        .contentShape(Capsule())
                        .onTapGesture { onTap(dish) }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(dish.name)
                        .accessibilityAddTraits(isPicked ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction { onTap(dish) }
                }
            }
            .padding(.horizontal, 16)
        }
        .softEdges(.horizontal)
        // Browsing the results shouldn't take the keyboard away.
        .scrollDismissesKeyboard(.never)
    }
}

/// A dish as she sees it in the strip, and beside her finger while she drags.
struct DishPill: View {
    @Environment(ThemeStore.self) private var theme
    let icon: String
    let name: String
    let lit: Bool

    var body: some View {
        HStack(spacing: 7) {
            Text(icon).font(.system(size: 18))
            Text(name)
                .font(bloomBody(14, weight: .semibold))
                .foregroundStyle(lit ? .white : theme.color("deep"))
                .lineLimit(1)
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(Capsule().fill(theme.color(lit ? "primaryStrong" : "surfaceSoft")))
    }
}

/// Docked under the menu. Search is always there; the dishes come up when she
/// taps a day, types, or asks for them, and she can leave them out.
struct DishTray: View {
    @Environment(ThemeStore.self) private var theme
    @Environment(SoundStore.self) private var sound
    @Environment(DinnerStore.self) private var dinners
    @Environment(KitchenStore.self) private var kitchen
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var query = ""
    @State private var filter = DishFilter.all
    @State private var typing = false
    @AppStorage("dinners.trayOpen") private var staysOpen = false

    private var isOpen: Bool {
        staysOpen || typing || !query.isEmpty || filter != .all || dinners.waiting != nil || dinners.picked != nil
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 0) {
                if let dish = dinners.picked {
                    inHand(dish)
                } else {
                    DishFinder(prompt: dinners.waiting.map { "Dinner for " + DinnerFormat.weekday($0) } ?? "Search dinners",
                               query: $query, filter: $filter, onTyping: { typing = $0 }) {
                        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                        if let first = found.first { pick(first) }
                    }
                }
                foldButton
            }
            .padding(.leading, 14)
            .padding(.trailing, 4)
            .contentShape(Rectangle())
            .simultaneousGesture(DragGesture(minimumDistance: 12).onEnded { drag in
                let aim = drag.predictedEndTranslation
                if abs(aim.height) > 40, abs(aim.height) > abs(aim.width) { fold(aim.height > 0) }
            })

            if isOpen {
                DishPills(dishes: found, picked: dinners.picked, onTap: pick)
                    .transition(.opacity)
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 10)
        .clipped()
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 22, topTrailingRadius: 22, style: .continuous)
                .fill(theme.color("surface"))
                .shadow(color: theme.color("shadow"), radius: 12, y: -3)
                // To the very edge, or days show below it when the phone is sideways.
                .ignoresSafeArea(edges: [.bottom, .horizontal])
        }
        .animation(reduceMotion || !theme.motionEnabled ? nil : BloomMotion.springSoft, value: isOpen)
    }

    private func inHand(_ dish: PlannedDish) -> some View {
        HStack(spacing: 0) {
            Text("Now tap a day for \(dish.name)")
                .font(bloomBody(14, weight: .semibold))
                .foregroundStyle(theme.color("deep"))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.leading, 4)
            Spacer(minLength: 0)
            Button { withAnimation(BloomMotion.springSoft) { dinners.picked = nil } } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(theme.color("primaryStrong"))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Put it back")
        }
    }

    private var foldButton: some View {
        Button { fold(isOpen) } label: {
            Image(systemName: isOpen ? "chevron.down" : "chevron.up")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(theme.color(isOpen ? "muted" : "deep"))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isOpen ? "Hide dishes" : "Show dishes")
    }

    /// Folding also puts everything down: no dish left in hand, no day left
    /// waiting, no keyboard left up.
    private func fold(_ away: Bool) {
        sound.play("modeswitch")
        withAnimation(reduceMotion || !theme.motionEnabled ? nil : BloomMotion.springSoft) {
            if away {
                closeSearch()
                dinners.picked = nil
                dinners.wait(on: nil)
            }
            staysOpen = !away
        }
    }

    private var found: [PlannedDish] {
        dinners.tray(recipes: kitchen.savedRecipes, query: query, filter: filter)
    }

    private func pick(_ dish: PlannedDish) {
        if let day = dinners.waiting {
            let result = withAnimation(BloomMotion.springSoft) { dinners.add(dish, to: day) }
            sound.play(result == .added ? "success" : "error")
            guard result == .added else { return }
            withAnimation(BloomMotion.springSoft) {
                dinners.wait(on: nil)
                closeSearch()
            }
            return
        }
        sound.play("memory")
        withAnimation(BloomMotion.springSoft) {
            dinners.picked = dinners.picked?.isSameDish(as: dish) == true ? nil : dish
            closeSearch()
        }
    }

    private func closeSearch() {
        KeyboardDismiss.now()
        typing = false
        query = ""
        filter = .all
    }
}

// MARK: - One day

struct DaySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ThemeStore.self) private var theme
    @Environment(SoundStore.self) private var sound
    @Environment(DinnerStore.self) private var dinners
    @Environment(KitchenStore.self) private var kitchen
    let day: String
    @State private var query = ""
    @State private var filter = DishFilter.all
    @State private var height = PresentationDetent.medium
    @State private var typing = false

    private var dishes: [PlannedDish] { dinners.plan.dishes(on: day) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if !dishes.isEmpty {
                        Card(padding: 6) {
                            VStack(spacing: 0) { ForEach(dishes) { row($0) } }
                        }
                    }
                    if dishes.count < DinnerPlan.maxDishes {
                        adder
                    } else {
                        Text("That's a full dinner: \(DinnerPlan.maxDishes) dishes.")
                            .font(bloomBody(14))
                            .foregroundStyle(theme.color("muted"))
                    }
                    // Out of the way while she types, never half under the keyboard.
                    if !dishes.isEmpty && !typing { moveAndClear }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(theme.color("bg"))
            .navigationTitle(DinnerFormat.day(day))
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: UUID.self) { id in
                SavedRecipeDetail(recipeId: id, closeBook: { dismiss() })
            }
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(DinnerFormat.day(day))
                        .font(bloomNumber(18, weight: .semibold))
                        .foregroundStyle(theme.color("deep"))
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .tint(theme.color("accentInk"))
        .presentationDetents([.medium, .large], selection: $height)
    }

    private func row(_ dish: PlannedDish) -> some View {
        let recipe = kitchen.savedRecipes.first { $0.id == dish.recipeId }
        return HStack(spacing: 10) {
            Text(DishBook.icon(for: dish.name)).font(.system(size: 22))
            if let recipe {
                NavigationLink(value: recipe.id) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(recipe.name)
                            .font(bloomBody(16, weight: .semibold))
                            .foregroundStyle(theme.color("text"))
                        Text((DinnerFormat.summary([dish], kitchen.savedRecipes) + ["Open recipe"]).joined(separator: " \u{00B7} "))
                            .font(bloomBody(12))
                            .foregroundStyle(theme.color("deep"))
                    }
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                Text(dish.name)
                    .font(bloomBody(16, weight: .semibold))
                    .foregroundStyle(theme.color("text"))
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            }
            Button {
                sound.play("clear")
                withAnimation(BloomMotion.springSoft) { dinners.remove(dish, from: day) }
            } label: {
                Image(systemName: "minus.circle")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(theme.color("muted"))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Take off \(dish.name)")
        }
        .padding(.leading, 10)
    }

    private var adder: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Half a small phone minus a keyboard is nothing, so typing gets it all.
            DishFinder(prompt: "Add a dish", query: $query, filter: $filter, staysOpen: true, onTyping: { now in
                typing = now
                if now { height = .large }
            }) {
                let typed = query.trimmingCharacters(in: .whitespacesAndNewlines)
                if !typed.isEmpty { add(options.first { $0.name.lowercased() == typed.lowercased() } ?? PlannedDish(name: typed)) }
            }
            DishPills(dishes: options, onTap: add)
                .padding(.horizontal, -16)
        }
    }

    private var options: [PlannedDish] {
        dinners.tray(recipes: kitchen.savedRecipes, query: query, filter: filter)
            .filter { option in !dishes.contains { $0.isSameDish(as: option) } }
    }

    private func add(_ dish: PlannedDish) {
        let result = withAnimation(BloomMotion.springSoft) { dinners.add(dish, to: day) }
        sound.play(result == .added ? "success" : "error")
        if result == .added { query = "" }
    }

    private var moveAndClear: some View {
        VStack(alignment: .leading, spacing: 4) {
            DatePicker("Move to", selection: Binding(
                get: { DinnerCalendar.date(day) ?? Date() },
                set: { date in
                    if dinners.move(from: day, to: DinnerCalendar.key(date)) != .unchanged {
                        sound.play("success")
                        dismiss()
                    }
                }
            ), displayedComponents: .date)
            .font(bloomBody(15, weight: .semibold))
            .foregroundStyle(theme.color("deep"))
            .frame(minHeight: 48)
            Button(role: .destructive) {
                dinners.clear(day)
                sound.play("clear")
                dismiss()
            } label: {
                Label("Clear this dinner", systemImage: "trash")
                    .font(bloomBody(14, weight: .medium))
                    .frame(minHeight: 44)
            }
            .tint(.red)
        }
    }
}

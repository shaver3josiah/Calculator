import SwiftUI
import AVFoundation
import BloomCore

/// Kitchen > Dinners > Whiteboard: this week's picture up top, every past one
/// below.
struct BoardPanel: View {
    @Environment(ThemeStore.self) private var theme
    @Environment(DinnerStore.self) private var dinners
    @AppStorage("dinners.archiveOpen") private var archiveOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let board = dinners.boardsThisWeek.first {
                hero(board)
            } else {
                invitation
            }
            if !dinners.boards.isEmpty { archive }
        }
    }

    private var invitation: some View {
        Card {
            VStack(spacing: 14) {
                Image(systemName: "camera")
                    .font(.system(size: 34, weight: .light))
                    .foregroundStyle(theme.color("primaryStrong"))
                Text("Snap the menu whiteboard")
                    .font(bloomNumber(20, weight: .semibold))
                    .foregroundStyle(theme.color("deep"))
                Text("Every dinner gets its own checkbox.")
                    .font(bloomBody(14))
                    .foregroundStyle(theme.color("muted"))
                pictureButtons
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
        }
    }

    private func hero(_ board: Whiteboard) -> some View {
        Card(padding: 10) {
            VStack(spacing: 12) {
                Button { dinners.openBoard = board } label: {
                    if let image = BoardFiles.load(board.id, maxPixel: 1200) {
                        Color.clear
                            .aspectRatio(image.size, contentMode: .fit)
                            .overlay { BoardCanvas(image: image, boxes: board.boxes, tonight: BoardFormat.tonight(board))
                                    .allowsHitTesting(false)
                                    .accessibilityHidden(true)   // the button already says it all
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .contentShape(Rectangle())
                    } else {
                        missingPicture.frame(height: 160)
                    }
                }
                .buttonStyle(TactilePressStyle(cornerRadius: 14))
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { dinners.openBoard = board }
                .accessibilityLabel("Open this week's whiteboard full screen, \(BoardFormat.progress(board))")
                if !board.boxes.isEmpty { petalsDone(board) }
                HStack(spacing: 4) {
                    Text(BoardFormat.progress(board))
                        .foregroundStyle(theme.color("deep"))
                    Spacer(minLength: 0)
                    Menu {
                        Button("Take a picture", systemImage: "camera", action: openCamera)
                        Button("Choose one from Photos", systemImage: "photo") { dinners.pictureSource = .library }
                    } label: {
                        heroIcon("camera")
                    }
                    .accessibilityLabel("New picture")
                    Button { dinners.openBoard = board } label: { heroIcon("arrow.up.left.and.arrow.down.right") }
                        .buttonStyle(TactilePressStyle(cornerRadius: 22))
                        .accessibilityHidden(true)   // the picture itself already offers this
                }
                .font(bloomBody(15, weight: .semibold))
                .padding(.leading, 6)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func heroIcon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(theme.color("primaryStrong"))
            .frame(width: 44, height: 44)
            .background(Circle().fill(theme.color("surfaceSoft")))
            .contentShape(Circle())
    }

    /// The week at a glance: one bar per box, filled as dinners get checked off.
    private func petalsDone(_ board: Whiteboard) -> some View {
        HStack(spacing: 5) {
            ForEach(0..<board.boxes.count, id: \.self) { i in
                Capsule().fill(theme.color(i < board.doneCount ? "primaryStrong" : "surfaceSoft"))
            }
        }
        .frame(height: 5)
        .padding(.horizontal, 6)
        .accessibilityHidden(true)
    }

    private var pictureButtons: some View {
        VStack(spacing: 2) {
            Button(action: openCamera) {
                Label("Take a picture", systemImage: "camera.fill")
                    .font(bloomBody(15, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 22)
                    .frame(minHeight: 48)
                    .background(Capsule().fill(theme.color("primaryStrong")))
            }
            .buttonStyle(TactilePressStyle(cornerRadius: 24))
            .discoverable("board.camera", cornerRadius: 24)
            Button { dinners.pictureSource = .library } label: {
                Text("Choose one from Photos")
                    .font(bloomBody(14, weight: .semibold))
                    .foregroundStyle(theme.color("deep"))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func openCamera() {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            ToastCenter.shared.show(title: "No camera here", message: "Choose a picture from Photos instead.")
            return
        }
        // Once she has said no, iOS never asks again and the camera just opens black.
        let access = AVCaptureDevice.authorizationStatus(for: .video)
        guard access != .denied, access != .restricted else {
            ToastCenter.shared.show(title: "The camera is turned off",
                                    message: "Allow it in Settings, or choose a picture from Photos.")
            return
        }
        dinners.pictureSource = .camera
    }

    private var archive: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(BloomMotion.springSoft) { archiveOpen.toggle() }
            } label: {
                HStack(spacing: 8) {
                    Text("Archive")
                        .textCase(.uppercase)
                    Spacer()
                    Text("\(dinners.boards.count) saved \u{00B7} "
                         + BoardFiles.bytes(dinners.boards.map(\.id)).formatted(.byteCount(style: .file)))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .bold))
                        .rotationEffect(.degrees(archiveOpen ? 180 : 0))
                }
                .font(bloomBody(13, weight: .semibold))
                .foregroundStyle(theme.color("muted"))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Archive, \(dinners.boards.count) saved")
            .accessibilityValue(archiveOpen ? "open" : "closed")
            if archiveOpen {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 12)], spacing: 12) {
                    ForEach(dinners.archive) { thumb($0) }
                }
                .transition(.opacity)
            }
        }
    }

    private func thumb(_ board: Whiteboard) -> some View {
        Button { dinners.openBoard = board } label: {
            VStack(alignment: .leading, spacing: 6) {
                Color.clear
                    .frame(height: 104)
                    .overlay {
                        if let image = BoardFiles.load(board.id, maxPixel: 500) {
                            Image(uiImage: image).resizable().scaledToFill()
                        } else {
                            missingPicture
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                Text(BoardFormat.title(board))
                    .font(bloomNumber(14, weight: .semibold))
                    .foregroundStyle(theme.color("deep"))
                Text(BoardFormat.progress(board))
                    .font(bloomBody(12))
                    .foregroundStyle(theme.color("muted"))
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(theme.color("surface")))
        }
        .buttonStyle(TactilePressStyle(cornerRadius: 18))
        .accessibilityElement(children: .combine)
    }

    private var missingPicture: some View {
        ZStack {
            theme.color("surfaceSoft")
            Image(systemName: "photo").foregroundStyle(theme.color("muted"))
        }
    }
}

enum BoardFormat {
    static func title(_ board: Whiteboard) -> String {
        DinnerFormat.week(DinnerCalendar.date(board.week).map { DinnerCalendar.week(of: $0) } ?? [])
    }

    /// Today's weekday, but only on the menu for this very week.
    static func tonight(_ board: Whiteboard) -> Int? {
        let cal = DinnerCalendar.current
        guard let week = DinnerCalendar.date(board.week),
              cal.isDate(week, equalTo: Date(), toGranularity: .weekOfYear) else { return nil }
        return cal.component(.weekday, from: Date())
    }

    static func progress(_ board: Whiteboard) -> String {
        if board.boxes.isEmpty { return "No checkboxes yet" }
        if board.doneCount == board.boxes.count { return "All \(board.boxes.count) done" }
        return "\(board.doneCount) of \(board.boxes.count) done"
    }
}

/// The picture with her checkboxes on it. Same drawing in the panel and full
/// screen, so what she sees is always what she placed.
struct BoardCanvas: View {
    @Environment(ThemeStore.self) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let image: UIImage
    let boxes: [BoardBox]
    /// Today's weekday when this is the current week's menu.
    var tonight: Int?
    var placing = false
    var onTap: (CGPoint) -> Void = { _ in }
    var onTapBox: (BoardBox) -> Void = { _ in }

    var body: some View {
        GeometryReader { geo in
            // Seven lines on a small phone sit closer than a normal checkbox is
            // tall, so boxes and tap areas shrink to the gap between lines.
            let gap = BoardReader.spacing(boxes) * geo.size.height
            let side = min(max(gap * 0.74, 13), 26)
            Image(uiImage: image)
                .resizable()
                .contentShape(Rectangle())
                .gesture(SpatialTapGesture().onEnded { tap in
                    onTap(CGPoint(x: tap.location.x / geo.size.width, y: tap.location.y / geo.size.height))
                })
                .accessibilityLabel("Whiteboard picture")
            ForEach(boxes) { box in
                if let right = box.right {
                    // From the box to just past the writing, never off the picture.
                    let start = box.x * geo.size.width - side / 2
                    let end = min(right * geo.size.width + side / 2, geo.size.width - 3)
                    lineGlow(box)
                        .frame(width: max(end - start, side), height: gap * 0.86)
                        .position(x: (start + end) / 2, y: box.y * geo.size.height)
                        .allowsHitTesting(false)
                }
                mark(box, side: side, reach: min(max(gap, side), 44))
                    .position(x: box.x * geo.size.width, y: box.y * geo.size.height)
                    .transition(.scale(scale: 0.2).combined(with: .opacity))
            }
        }
    }

    /// A highlighter sweeps over a finished line; tonight's line breathes gold.
    private func lineGlow(_ box: BoardBox) -> some View {
        ZStack {
            Capsule()
                .fill(theme.color("primary").opacity(0.34))
                .scaleEffect(x: box.checked ? 1 : 0, anchor: .leading)
                .blendMode(.multiply)
            if box.day != nil, box.day == tonight, !box.checked {
                Capsule()
                    .strokeBorder(theme.color("flowerCenter"), lineWidth: 2)
                    .phaseAnimator(reduceMotion || !theme.motionEnabled ? [1.0] : [1.0, 0.35]) { view, glow in
                        view.opacity(glow)
                    } animation: { _ in .easeInOut(duration: 1.3) }
                    .transition(.opacity)
            }
        }
    }

    private func mark(_ box: BoardBox, side: CGFloat, reach: CGFloat) -> some View {
        Button { onTapBox(box) } label: {
            RoundedRectangle(cornerRadius: side * 0.3, style: .continuous)
                .fill(box.checked ? theme.color("primaryStrong") : Color.white.opacity(0.9))
                .strokeBorder(theme.color("primaryStrong"), lineWidth: max(side * 0.09, 1.5))
                .overlay {
                    Tick()
                        .trim(from: 0, to: box.checked ? 1 : 0)
                        .stroke(.white, style: StrokeStyle(lineWidth: side * 0.13, lineCap: .round, lineJoin: .round))
                }
                .frame(width: side, height: side)
                .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
                .frame(width: 44, height: reach)
                .contentShape(Rectangle())
        }
        .buttonStyle(TactilePressStyle(cornerRadius: 12))
        .accessibilityLabel((placing ? "Remove checkbox" : "Checkbox")
                            + (box.day.map { ", \(Calendar.current.weekdaySymbols[$0 - 1])" } ?? ""))
        .accessibilityValue(box.checked ? "checked" : "not checked")
    }

    /// Drawn as one stroke so it can write itself in.
    private struct Tick: Shape {
        func path(in r: CGRect) -> Path {
            Path { p in
                p.move(to: CGPoint(x: r.minX + r.width * 0.27, y: r.minY + r.height * 0.53))
                p.addLine(to: CGPoint(x: r.minX + r.width * 0.44, y: r.minY + r.height * 0.70))
                p.addLine(to: CGPoint(x: r.minX + r.width * 0.74, y: r.minY + r.height * 0.33))
            }
        }
    }
}

/// The picture on the whole screen, either way up. X always goes back to the
/// app. Tapping a dinner checks it off; tapping anywhere else hides everything
/// but the X.
struct BoardViewer: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var vSize
    @Environment(ThemeStore.self) private var theme
    @Environment(SoundStore.self) private var sound
    @Environment(DinnerStore.self) private var dinners
    let boardId: UUID
    @State private var placing: Bool
    @State private var controls = true
    /// The lines the app found on this picture; nil until it has looked.
    @State private var found: [BoardBox]?
    @State private var turned = false
    @State private var confirmDelete = false
    @State private var ticks = 0
    @State private var petals = (count: 0, x: 0.5, y: 0.5)
    @State private var finales = 0

    init(board: Whiteboard, placing: Bool) {
        boardId = board.id
        _placing = State(initialValue: placing)
    }

    private var showsControls: Bool { controls || placing }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let board = dinners.board(boardId) {
                if let image = BoardFiles.load(boardId, maxPixel: Int(BoardFiles.maxEdge)) {
                    picture(image, board)
                        // Controls get their own space, so they never cover the
                        // picture. Hide them and it takes the whole screen.
                        .padding(.vertical, showsControls ? 62 : 0)
                        .ignoresSafeArea(.container, edges: showsControls ? [] : .all)
                } else {
                    ContentUnavailableView("This picture is missing", systemImage: "photo")
                        .colorScheme(.dark)
                }
                if theme.petalsOn {
                    ZStack {
                        PetalBurstView(trigger: finales, originX: 0.2, originY: 0.35)
                        PetalBurstView(trigger: finales, originX: 0.5, originY: 0.2)
                        PetalBurstView(trigger: finales, originX: 0.8, originY: 0.35)
                    }
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                }
                VStack {
                    topBar(board)
                    Spacer()
                    if showsControls { bottomBar.transition(.opacity) }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .dynamicTypeSize(...DynamicTypeSize.large)
        .sensoryFeedback(.impact(weight: .light), trigger: ticks) { _, _ in sound.hapticsEnabled }
        .sensoryFeedback(.success, trigger: finales) { _, _ in sound.hapticsEnabled }
        // Sideways the picture fills the screen, so get out of its way.
        .onChange(of: vSize, initial: true) { _, size in controls = size != .compact }
        .task(id: placing) { if placing { await findLines() } }
        // Both ways up while the picture is open, even if she pinned the app.
        .onAppear { OrientationLock.apply(.auto) }
        .onDisappear { OrientationLock.restore(theme.orientation, turned: turned) }
        .confirmationDialog("Delete this whiteboard?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                dismiss()
                dinners.deleteBoard(boardId)
            }
        } message: {
            Text("The picture and its checkboxes will be gone for good.")
        }
    }

    private func picture(_ image: UIImage, _ board: Whiteboard) -> some View {
        ZoomablePicture(aspect: image.size.width / max(image.size.height, 1), onTapOutside: toggleControls) {
            ZStack {
                BoardCanvas(image: image, boxes: board.boxes, tonight: BoardFormat.tonight(board),
                            placing: placing, onTap: tapPicture, onTapBox: tapBox)
                    .animation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.62), value: board.boxes)
                if theme.petalsOn {
                    PetalBurstView(trigger: petals.count, originX: petals.x, originY: petals.y)
                        .allowsHitTesting(false)
                }
            }
            .environment(theme)
        }
    }

    // MARK: Controls

    private func topBar(_ board: Whiteboard) -> some View {
        HStack(spacing: 10) {
            circle("trash", "Delete whiteboard") { confirmDelete = true }
                // Only while editing; it still holds its place so the title stays centered.
                .opacity(placing ? 1 : 0)
                .allowsHitTesting(placing)
                .accessibilityHidden(!placing)
            Spacer(minLength: 0)
            if showsControls {
                Text(placing ? hint(board) : BoardFormat.progress(board))
                    .font(bloomBody(14, weight: .semibold))
                    .foregroundStyle(theme.color("deep"))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .contentTransition(.numericText())
                    .padding(.horizontal, 16)
                    .frame(height: 40)
                    .background(Capsule().fill(theme.color("surface")))
                    .transition(.opacity)
            }
            Spacer(minLength: 0)
            circle("xmark", "Close picture") { dismiss() }
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                modeButton("Check off", symbol: "checkmark.square", isOn: !placing) { placing = false }
                modeButton("Edit boxes", symbol: "plus.square", isOn: placing) { placing = true }
            }
            .padding(4)
            .background(Capsule().fill(theme.color("surface")))
            circle("rotate.right", "Turn sideways") {
                turned = true
                OrientationLock.turn()
            }
        }
    }

    private func circle(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(theme.color("primaryStrong"))
                .frame(width: 46, height: 46)
                .background(Circle().fill(theme.color("surface")))
                .shadow(color: .black.opacity(0.25), radius: 4, y: 1)
                .contentShape(Circle())
        }
        .buttonStyle(TactilePressStyle(cornerRadius: 23))
        .accessibilityLabel(label)
    }

    private func modeButton(_ title: String, symbol: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button {
            guard !isOn else { return }
            sound.play("modeswitch")
            withAnimation(BloomMotion.springSoft, action)
        } label: {
            Label(title, systemImage: symbol)
                .font(bloomBody(14, weight: .semibold))
                .lineLimit(1)
                .foregroundStyle(isOn ? .white : theme.color("muted"))
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(Capsule().fill(isOn ? theme.color("primaryStrong") : .clear))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func hint(_ board: Whiteboard) -> String {
        guard let found else { return "Reading your menu\u{2026}" }
        if board.boxes.isEmpty { return "Tap the picture to add a box" }
        return found.isEmpty ? "Tap a box to take it away" : "Tap a line to add or remove"
    }

    private func toggleControls() {
        guard !placing else { return }
        withAnimation(.easeInOut(duration: 0.2)) { controls.toggle() }
    }

    // MARK: Boxes

    /// Looks for each day's line and pops a box beside it, one after another.
    private func findLines() async {
        if found == nil { found = BoardReader.boxes(for: await BoardFiles.read(boardId)) }
        // Never adds to boxes she already has.
        guard let found, dinners.board(boardId)?.boxes.isEmpty == true else { return }
        for box in found {
            dinners.editBoxes(boardId) { $0.append(box) }
            ticks += 1
            // Closing early cancels the wait, not the boxes still to come.
            if !reduceMotion { try? await Task.sleep(for: .milliseconds(90)) }
        }
    }

    private func tapPicture(_ point: CGPoint) {
        let boxes = dinners.board(boardId)?.boxes ?? []
        if let hit = BoardReader.box(at: point.x, point.y, in: boxes) { return tapBox(hit) }
        guard placing else { return toggleControls() }
        ticks += 1
        sound.play("memory")
        // On a line the app knows, the box lands exactly where it belongs.
        var new = BoardReader.box(at: point.x, point.y, in: found ?? []) ?? BoardBox(x: point.x, y: point.y)
        new.id = UUID()
        dinners.editBoxes(boardId) { $0.append(new) }
    }

    private func tapBox(_ box: BoardBox) {
        ticks += 1
        if placing {
            sound.play("clear")
            dinners.editBoxes(boardId) { $0.removeAll { $0.id == box.id } }
            return
        }
        dinners.editBoxes(boardId) { boxes in
            guard let i = boxes.firstIndex(where: { $0.id == box.id }) else { return }
            boxes[i].checked.toggle()
        }
        guard !box.checked else { return sound.play("clear") }
        petals = (petals.count + 1, box.x, box.y)
        if let board = dinners.board(boardId), board.doneCount == board.boxes.count, board.boxes.count > 1 {
            finales += 1
            sound.play("easteregg")
        } else {
            sound.play("success")
        }
    }
}

// MARK: - UIKit bridges

/// Pinch to read small handwriting. UIScrollView because it already zooms around
/// her fingers and pans with momentum; SwiftUI's own gestures do neither.
private struct ZoomablePicture<Content: View>: UIViewRepresentable {
    let aspect: CGFloat
    let onTapOutside: () -> Void
    @ViewBuilder let content: () -> Content

    func makeCoordinator() -> Coordinator {
        Coordinator(UIHostingController(rootView: content()), onTapOutside: onTapOutside)
    }

    func makeUIView(context: Context) -> FittingScrollView {
        let host = context.coordinator.host
        host.view.backgroundColor = .clear
        host.safeAreaRegions = []
        let scroll = FittingScrollView(picture: host.view, aspect: aspect)
        scroll.delegate = context.coordinator
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tappedOutside))
        tap.delegate = context.coordinator
        scroll.addGestureRecognizer(tap)
        return scroll
    }

    func updateUIView(_ scroll: FittingScrollView, context: Context) {
        context.coordinator.host.rootView = content()
        context.coordinator.onTapOutside = onTapOutside
    }

    final class Coordinator: NSObject, UIScrollViewDelegate, UIGestureRecognizerDelegate {
        let host: UIHostingController<Content>
        var onTapOutside: () -> Void
        init(_ host: UIHostingController<Content>, onTapOutside: @escaping () -> Void) {
            self.host = host
            self.onTapOutside = onTapOutside
        }
        @objc func tappedOutside() { onTapOutside() }
        /// Only the black around the picture; the picture handles its own taps.
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool { touch.view === g.view }
        func viewForZooming(in scrollView: UIScrollView) -> UIView? { host.view }
    }
}

private final class FittingScrollView: UIScrollView {
    private let picture: UIView
    private let aspect: CGFloat
    private var fitted = CGSize.zero

    init(picture: UIView, aspect: CGFloat) {
        self.picture = picture
        self.aspect = aspect
        super.init(frame: .zero)
        maximumZoomScale = 5
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        clipsToBounds = true
        addSubview(picture)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0 else { return }
        // Refit on first layout and whenever the phone turns. Showing or hiding
        // the controls only changes the height, and keeps her place.
        if bounds.size != fitted {
            let zoom = fitted.width == bounds.width ? zoomScale : 1
            let middle = CGPoint(x: bounds.midX / max(contentSize.width, 1), y: bounds.midY / max(contentSize.height, 1))
            fitted = bounds.size
            zoomScale = 1
            let width = min(bounds.width, bounds.height * aspect)
            picture.frame = CGRect(x: 0, y: 0, width: width, height: width / aspect)
            contentSize = picture.frame.size
            if zoom > 1 {
                zoomScale = zoom
                contentOffset = CGPoint(
                    x: min(max(middle.x * contentSize.width - bounds.width / 2, 0), max(contentSize.width - bounds.width, 0)),
                    y: min(max(middle.y * contentSize.height - bounds.height / 2, 0), max(contentSize.height - bounds.height, 0)))
            }
        }
        picture.center = CGPoint(x: max(contentSize.width, bounds.width) / 2,
                                 y: max(contentSize.height, bounds.height) / 2)
    }
}

/// The system camera, or the system photo picker. Neither gives the app access
/// to her library.
private struct PicturePicker: UIViewControllerRepresentable {
    let source: PictureSource
    let onFinish: (UIImage?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = source == .camera ? .camera : .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onFinish: (UIImage?) -> Void
        init(_ onFinish: @escaping (UIImage?) -> Void) { self.onFinish = onFinish }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            onFinish(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { onFinish(nil) }
    }
}

/// Everything Dinners presents over the app. Attached in RootView, above the
/// portrait/landscape switch, so turning the phone never closes the camera.
struct DinnerPresentations: ViewModifier {
    @Environment(DinnerStore.self) private var dinners

    func body(content: Content) -> some View {
        @Bindable var d = dinners
        content
            .sheet(item: $d.openDay) { DaySheet(day: $0.id) }
            .fullScreenCover(item: $d.pictureSource, onDismiss: { dinners.openJustTaken() }) { source in
                PicturePicker(source: source) { image in
                    if let image { dinners.keep(image) }
                    dinners.pictureSource = nil
                }
                .ignoresSafeArea()
            }
            .fullScreenCover(item: $d.openBoard, onDismiss: { dinners.isNewBoard = false }) {
                BoardViewer(board: $0, placing: dinners.isNewBoard)
            }
    }
}

import SwiftUI
import AVFoundation
import BloomCore

/// Kitchen > Dinners > Whiteboard: this week's picture up top, every past one
/// below.
struct BoardPanel: View {
    @Environment(ThemeStore.self) private var theme
    @Environment(DinnerStore.self) private var dinners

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
                Text("Then tap your picture to add checkboxes.")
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
                            .overlay { BoardCanvas(image: image, boxes: board.boxes).allowsHitTesting(false) }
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
                .accessibilityLabel("This week's whiteboard, \(BoardFormat.progress(board))")
                Text(BoardFormat.progress(board))
                    .font(bloomBody(14, weight: .semibold))
                    .foregroundStyle(theme.color("deep"))
                pictureButtons
            }
            .frame(maxWidth: .infinity)
        }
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
                    .font(bloomBody(13, weight: .semibold))
                    .foregroundStyle(theme.color("accentInk"))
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
            HStack {
                Text("Archive")
                    .textCase(.uppercase)
                Spacer()
                Text("\(dinners.boards.count) saved \u{00B7} "
                     + BoardFiles.bytes(dinners.boards.map(\.id)).formatted(.byteCount(style: .file)))
            }
            .font(bloomBody(13, weight: .semibold))
            .foregroundStyle(theme.color("muted"))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 12)], spacing: 12) {
                ForEach(dinners.archive) { thumb($0) }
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

    static func progress(_ board: Whiteboard) -> String {
        if board.boxes.isEmpty { return "No checkboxes yet" }
        if board.doneCount == board.boxes.count { return "All \(board.boxes.count) done" }
        return "\(board.doneCount) of \(board.boxes.count) done"
    }
}

/// The picture with her checkboxes on it. Same drawing in the panel and in the
/// editor, so what she sees is always what she placed.
struct BoardCanvas: View {
    @Environment(ThemeStore.self) private var theme
    let image: UIImage
    let boxes: [BoardBox]
    var placing = false
    var onPlace: (CGPoint) -> Void = { _ in }
    var onTapBox: (BoardBox) -> Void = { _ in }

    var body: some View {
        GeometryReader { geo in
            Image(uiImage: image)
                .resizable()
                .contentShape(Rectangle())
                .gesture(SpatialTapGesture().onEnded { tap in
                    onPlace(CGPoint(x: tap.location.x / geo.size.width, y: tap.location.y / geo.size.height))
                })
                .accessibilityLabel("Whiteboard picture")
            ForEach(boxes) { box in
                mark(box)
                    .position(x: box.x * geo.size.width, y: box.y * geo.size.height)
                    .transition(.scale.combined(with: .opacity))
            }
        }
    }

    private func mark(_ box: BoardBox) -> some View {
        Button { onTapBox(box) } label: {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(box.checked ? theme.color("primaryStrong") : Color.white.opacity(0.85))
                .strokeBorder(theme.color("primaryStrong"), lineWidth: 2.5)
                .overlay {
                    if box.checked {
                        Image(systemName: "checkmark")
                            .font(.system(size: 14, weight: .heavy))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 26, height: 26)
                .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(TactilePressStyle(cornerRadius: 12))
        .accessibilityLabel(placing ? "Remove checkbox" : "Checkbox")
        .accessibilityValue(box.checked ? "checked" : "not checked")
    }
}

/// Full-screen picture. Two plain modes instead of hidden gestures: adding
/// boxes, or checking them off, so a stray tap while cooking never adds one.
struct BoardEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(ThemeStore.self) private var theme
    @Environment(SoundStore.self) private var sound
    @Environment(DinnerStore.self) private var dinners
    let boardId: UUID
    @State private var placing: Bool
    @State private var confirmDelete = false
    @State private var ticks = 0

    init(board: Whiteboard) {
        boardId = board.id
        _placing = State(initialValue: board.boxes.isEmpty)
    }

    var body: some View {
        VStack(spacing: 0) {
            if let board = dinners.board(boardId) {
                topBar(board)
                if let image = BoardFiles.load(boardId, maxPixel: Int(BoardFiles.maxEdge)) {
                    ZoomablePicture(aspect: image.size.width / max(image.size.height, 1)) {
                        BoardCanvas(image: image, boxes: board.boxes, placing: placing, onPlace: place, onTapBox: tapBox)
                            .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.65), value: board.boxes)
                            .environment(theme)
                    }
                } else {
                    ContentUnavailableView("This picture is missing", systemImage: "photo")
                }
                bottomBar(board)
            }
        }
        .background(theme.color("bg").ignoresSafeArea())
        .dynamicTypeSize(...DynamicTypeSize.large)
        .sensoryFeedback(.impact(weight: .light), trigger: ticks) { _, _ in sound.hapticsEnabled }
        .confirmationDialog("Delete this whiteboard?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                dismiss()
                dinners.deleteBoard(boardId)
            }
        } message: {
            Text("The picture and its checkboxes will be gone for good.")
        }
    }

    private func topBar(_ board: Whiteboard) -> some View {
        HStack {
            Button { confirmDelete = true } label: {
                Image(systemName: "trash")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(theme.color("muted"))
                    .frame(width: 60, height: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Delete whiteboard")
            Spacer()
            VStack(spacing: 1) {
                Text(BoardFormat.title(board))
                    .font(bloomNumber(18, weight: .semibold))
                    .foregroundStyle(theme.color("deep"))
                Text(BoardFormat.progress(board))
                    .font(bloomBody(12, weight: .semibold))
                    .foregroundStyle(theme.color("muted"))
            }
            Spacer()
            Button("Done") { dismiss() }
                .font(bloomBody(16, weight: .bold))
                .foregroundStyle(theme.color("accentInk"))
                .frame(width: 60, height: 44, alignment: .trailing)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 18)
        .padding(.vertical, 6)
    }

    private func bottomBar(_ board: Whiteboard) -> some View {
        VStack(spacing: 10) {
            Text(hint(board))
                .font(bloomBody(14, weight: .semibold))
                .foregroundStyle(theme.color("muted"))
            HStack(spacing: 4) {
                modeButton("Add boxes", symbol: "plus.square", isOn: placing) { placing = true }
                modeButton("Check off", symbol: "checkmark.square", isOn: !placing) { placing = false }
            }
            .padding(4)
            .background(Capsule().fill(theme.color("surfaceSoft")))
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    private func hint(_ board: Whiteboard) -> String {
        if placing {
            return board.boxes.isEmpty ? "Tap the picture to add a checkbox" : "Tap a box again to take it away"
        }
        return board.boxes.isEmpty ? "Add some boxes first" : "Tap a box to check it off"
    }

    private func modeButton(_ title: String, symbol: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button {
            guard !isOn else { return }
            sound.play("modeswitch")
            withAnimation(BloomMotion.springSoft, action)
        } label: {
            Label(title, systemImage: symbol)
                .font(bloomBody(15, weight: .semibold))
                .foregroundStyle(isOn ? .white : theme.color("muted"))
                .frame(maxWidth: 180, minHeight: 44)
                .background(Capsule().fill(isOn ? theme.color("primaryStrong") : .clear))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func place(_ point: CGPoint) {
        guard placing else { return }
        ticks += 1
        sound.play("memory")
        dinners.editBoxes(boardId) { $0.append(BoardBox(x: point.x, y: point.y)) }
    }

    private func tapBox(_ box: BoardBox) {
        ticks += 1
        if placing {
            sound.play("clear")
            dinners.editBoxes(boardId) { $0.removeAll { $0.id == box.id } }
            return
        }
        sound.play(box.checked ? "clear" : "success")
        dinners.editBoxes(boardId) { boxes in
            guard let i = boxes.firstIndex(where: { $0.id == box.id }) else { return }
            boxes[i].checked.toggle()
        }
    }
}

// MARK: - UIKit bridges

/// Pinch to read small handwriting. UIScrollView because it already zooms around
/// her fingers and pans with momentum; SwiftUI's own gestures do neither.
private struct ZoomablePicture<Content: View>: UIViewRepresentable {
    let aspect: CGFloat
    @ViewBuilder let content: () -> Content

    func makeCoordinator() -> Coordinator { Coordinator(UIHostingController(rootView: content())) }

    func makeUIView(context: Context) -> FittingScrollView {
        let host = context.coordinator.host
        host.view.backgroundColor = .clear
        host.safeAreaRegions = []
        let scroll = FittingScrollView(picture: host.view, aspect: aspect)
        scroll.delegate = context.coordinator
        return scroll
    }

    func updateUIView(_ scroll: FittingScrollView, context: Context) {
        context.coordinator.host.rootView = content()
    }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        let host: UIHostingController<Content>
        init(_ host: UIHostingController<Content>) { self.host = host }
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
        // Refit on first layout and whenever the phone turns.
        if bounds.size != fitted {
            fitted = bounds.size
            zoomScale = 1
            let width = min(bounds.width, bounds.height * aspect)
            picture.frame = CGRect(x: 0, y: 0, width: width, height: width / aspect)
            contentSize = picture.frame.size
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
            .fullScreenCover(item: $d.openBoard) { BoardEditor(board: $0) }
    }
}

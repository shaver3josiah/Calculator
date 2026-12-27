import SwiftUI

/// Laid over anything she can pick up. SwiftUI's own onDrag puts the label right
/// under the finger, where she can't read it; UIKit lets us say where it goes.
struct LeftOfFingerDrag: UIViewRepresentable {
    @Environment(ThemeStore.self) private var theme
    let icon: String
    let name: String
    let lift: () -> Void

    /// Finger to the end of the words: a fingertip's reach, and a little air.
    private static let gap: CGFloat = 28

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.accessibilityElementsHidden = true   // the day or dish beneath speaks for itself
        let drag = UIDragInteraction(delegate: context.coordinator)
        drag.isEnabled = true
        view.addInteraction(drag)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.source = self
        context.coordinator.theme = theme   // the environment is only readable here
    }

    func makeCoordinator() -> Coordinator { Coordinator(source: self) }

    @MainActor
    private func label(_ theme: ThemeStore, scale: CGFloat) -> UIImage? {
        let renderer = ImageRenderer(content: DishPill(icon: icon, name: name, lit: true).environment(theme))
        renderer.scale = scale
        renderer.proposedSize = ProposedViewSize(width: 240, height: nil)
        return renderer.uiImage
    }

    @MainActor
    final class Coordinator: NSObject, UIDragInteractionDelegate {
        var source: LeftOfFingerDrag
        var theme: ThemeStore?
        init(source: LeftOfFingerDrag) { self.source = source }

        func dragInteraction(_ interaction: UIDragInteraction, itemsForBeginning session: UIDragSession) -> [UIDragItem] {
            source.lift()
            return [UIDragItem(itemProvider: NSItemProvider(object: source.name as NSString))]
        }

        func dragInteraction(_ interaction: UIDragInteraction, previewForLifting item: UIDragItem,
                             session: UIDragSession) -> UITargetedDragPreview? {
            guard let view = interaction.view, view.window != nil, let theme,
                  let image = source.label(theme, scale: view.traitCollection.displayScale) else { return nil }
            let words = UIImageView(image: image)
            let look = UIDragPreviewParameters()
            look.backgroundColor = .clear
            look.visiblePath = UIBezierPath(roundedRect: words.bounds, cornerRadius: words.bounds.height / 2)
            let finger = session.location(in: view)
            let center = CGPoint(x: finger.x - LeftOfFingerDrag.gap - words.bounds.width / 2, y: finger.y)
            return UITargetedDragPreview(view: words, parameters: look,
                                         target: UIDragPreviewTarget(container: view, center: center))
        }
    }
}

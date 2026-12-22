import SwiftUI

struct Card<Content: View>: View {
    @Environment(ThemeStore.self) private var themeStore
    var padding: CGFloat = 18
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .background(themeStore.color("surface"))
            .clipShape(RoundedRectangle(cornerRadius: themeStore.radius))
            .shadow(color: themeStore.color("shadow"), radius: 14, x: 0, y: 8)
    }
}

extension View {
    /// Scrolling content melts away at the edge instead of being cut through
    /// mid-letter. Sits inside the page's own 16pt margin, so nothing at rest fades.
    func softEdges(_ edges: Edge.Set, _ length: CGFloat = 14) -> some View {
        mask {
            VStack(spacing: 0) {
                if edges.contains(.top) { fade(.top, .bottom).frame(height: length) }
                HStack(spacing: 0) {
                    if edges.contains(.leading) { fade(.leading, .trailing).frame(width: length) }
                    Color.black
                    if edges.contains(.trailing) { fade(.trailing, .leading).frame(width: length) }
                }
            }
            .ignoresSafeArea()
        }
    }

    private func fade(_ from: UnitPoint, _ to: UnitPoint) -> LinearGradient {
        LinearGradient(colors: [.clear, .black], startPoint: from, endPoint: to)
    }
}

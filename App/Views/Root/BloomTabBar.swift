import SwiftUI

struct BloomTabBar: View {
    @Environment(ThemeStore.self) private var themeStore
    @Binding var selection: BloomTab
    var onSelect: (BloomTab) -> Void
    var onSwipeUp: (BloomTab) -> Void = { _ in }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(themeStore.tabs) { tab in
                BloomTabButton(
                    tab: tab,
                    isActive: tab == selection,
                    showLabel: themeStore.nameEveryTab || tab == selection
                ) {
                    if selection != tab { onSelect(tab) }
                }
                .simultaneousGesture(DragGesture(minimumDistance: 12).onEnded { drag in
                    // Where the flick was headed, so a short quick one counts too.
                    let aim = drag.predictedEndTranslation
                    if aim.height < -40, abs(aim.width) < -aim.height {
                        onSwipeUp(tab)
                    }
                })
            }
        }
        .padding(.top, 6)
        .padding(.bottom, 4)
        .padding(.horizontal, 6)
        .background(themeStore.color("surface"))
        .overlay(alignment: .top) {
            Rectangle()
                .fill(themeStore.color("line"))
                .frame(height: 1)
        }
    }
}

/// Every tab keeps its own seventh of the bar, named or not: if the named one
/// grew, the others would slide out from under her thumb.
private struct BloomTabButton: View {
    @Environment(ThemeStore.self) private var theme
    let tab: BloomTab
    let isActive: Bool
    let showLabel: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 2) {
                Image(systemName: tab.symbol)
                    .font(.system(size: showLabel ? 17 : 20, weight: isActive ? .semibold : .regular))
                    .frame(height: 22)
                if showLabel {
                    Text(tab.label)
                        .font(bloomBody(10, weight: isActive ? .bold : .regular))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .foregroundStyle(theme.color(isActive ? "accentInk" : "muted"))
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background {
                if isActive {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme.color("surfaceSoft"))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.label)
        .accessibilityIdentifier("tab-" + tab.rawValue)   // a page can hold a "Lists" button too
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

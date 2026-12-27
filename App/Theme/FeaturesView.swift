import SwiftUI

/// Parts of the app she can put away. Raw values are saved, and the tab ones
/// match BloomTab. Calculator, Dinners and Recipe are always there.
enum Feature: String, CaseIterable {
    case whiteboard, convert, visualize
    case proj, lists, kitchen, tools, budget, music

    /// Away until she asks for them.
    static let hiddenAtFirst: Set<String> = [Feature.visualize.rawValue]

    static let inKitchen: [Feature] = [.whiteboard, .convert, .visualize]
    static let tabs: [Feature] = allCases.filter { BloomTab(rawValue: $0.rawValue) != nil }

    var title: String { BloomTab(rawValue: rawValue)?.label ?? rawValue.capitalized }

    var symbol: String {
        switch self {
        case .whiteboard: return "checklist"
        case .convert: return "scalemass"
        case .visualize: return "eye"
        default: return BloomTab(rawValue: rawValue)?.symbol ?? "circle"
        }
    }

    var detail: String {
        switch self {
        case .whiteboard: return "Check dinners off a photo of the menu"
        case .convert: return "Cups, spoons and grams"
        case .visualize: return "See a recipe laid out on the counter"
        case .proj: return "Watch savings grow"
        case .lists: return "Shopping lists and notes"
        case .kitchen: return "Dinners and recipes"
        case .tools: return "Everyday money helpers"
        case .budget: return "The month and the year"
        case .music: return "Chords and songs"
        }
    }
}

/// Settings > Features: one switch per part of the app.
struct FeaturesView: View {
    @Environment(ThemeStore.self) private var theme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                section("In the kitchen", Feature.inKitchen)
                section("Tabs", Feature.tabs)
                Text("Turning something off only hides it. Nothing is deleted.")
                    .font(bloomBody(12))
                    .foregroundStyle(theme.color("muted"))
            }
            .padding(20)
        }
        .background(theme.color("bg"))
        .navigationTitle("Features")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func section(_ title: String, _ features: [Feature]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(bloomBody(13, weight: .semibold))
                .foregroundStyle(theme.color("muted"))
                .textCase(.uppercase)
            VStack(spacing: 0) {
                ForEach(features, id: \.self) { feature in
                    row(feature)
                    if feature != features.last {
                        Divider().overlay(theme.color("line")).padding(.leading, 40)
                    }
                }
            }
            .padding(.horizontal, 14)
            .background(theme.color("surface"))
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }

    private func row(_ feature: Feature) -> some View {
        Toggle(isOn: Binding(get: { theme.shows(feature) }, set: { theme.show(feature, $0) })) {
            SettingsLabel(symbol: feature.symbol, title: feature.title, detail: feature.detail)
        }
        .tint(theme.color("primaryStrong"))
        .padding(.vertical, 10)
    }
}

struct SettingsLabel: View {
    @Environment(ThemeStore.self) private var theme
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(theme.color("accentInk"))
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(bloomBody(15, weight: .semibold))
                    .foregroundStyle(theme.color("text"))
                Text(detail)
                    .font(bloomBody(12))
                    .foregroundStyle(theme.color("muted"))
            }
        }
    }
}

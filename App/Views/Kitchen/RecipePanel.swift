import SwiftUI
import BloomCore

struct RecipePanel: View {
    @Environment(ThemeStore.self) private var theme
    @Environment(DraftStore.self) private var drafts

    private static let modes = [(tag: "write", label: "Write"), (tag: "link", label: "From a link"), (tag: "share", label: "Share")]

    var body: some View {
        VStack(spacing: 14) {
            MyRecipesButton()

            KTabBar(items: Self.modes.map { $0.label }, selection: Binding(
                get: { Self.modes.first { $0.tag == drafts.picks.recipeMode }?.label ?? "Write" },
                set: { label in drafts.picks.recipeMode = Self.modes.first { $0.label == label }?.tag ?? "write" }
            ))
            .fixedSize()

            switch drafts.picks.recipeMode {
            case "link":
                RecipeLinkPanel()
            case "share":
                RecipeSharePanel()
            default:
                RecipeWritePanel()
            }
        }
    }
}

/// One look for every box on the form: tinted, so she can see where to tap.
private struct FormBox: ViewModifier {
    @Environment(ThemeStore.self) private var theme
    func body(content: Content) -> some View {
        content
            .padding(.leading, 12)
            .padding(.trailing, 6)
            .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(theme.color("surfaceSoft")))
    }
}

struct RecipeWritePanel: View {
    @Environment(ThemeStore.self) private var theme
    @Environment(KitchenStore.self) private var kitchen
    @Environment(ListsStore.self) private var lists
    @Environment(SoundStore.self) private var sound
    @Environment(DraftStore.self) private var drafts

    /// Read-side shorthand. Every field she types lives in the draft, so tapping
    /// another tab (which tears this view down) no longer costs her the recipe.
    private var w: RecipeWriteDraft { drafts.recipeWrite }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if kitchen.contains(w.savedId) {
                editingBanner
            }
            TextField("Recipe name", text: bind(\.name), prompt: Text("Recipe name").foregroundStyle(theme.color("muted")))
                .font(bloomBody(15))
                .foregroundStyle(theme.color("text"))
                .inputAccessories(bind(\.name))
                .modifier(FormBox())

            HStack(spacing: 8) {
                TextField("Serves 4", text: bind(\.serves), prompt: Text("Serves 4").foregroundStyle(theme.color("muted")))
                    .modifier(FormBox())
                TextField("45 min", text: bind(\.time), prompt: Text("45 min").foregroundStyle(theme.color("muted")))
                    .modifier(FormBox())
                HStack(spacing: 4) {
                    TextField("Calories", text: caloriesText, prompt: Text(w.calories == nil ? "Calories" : "0").foregroundStyle(theme.color("muted")))
                        .keyboardType(.numberPad)
                        .minimumScaleFactor(1)   // or it shrinks beside its own "cal"
                        .fixedSize(horizontal: w.calories != nil, vertical: false)
                    if w.calories != nil {
                        Text("cal").foregroundStyle(theme.color("muted"))
                        Spacer(minLength: 0)
                    }
                }
                .modifier(FormBox())
            }
            .font(bloomBody(14))
            .minimumScaleFactor(0.8)
            .foregroundStyle(theme.color("text"))

            HStack {
                sectionHeader("Kind of dish")
                Spacer()
                let kind = (w.category ?? DishBook.category(for: w.name)).rawValue
                Menu {
                    Picker("Kind of dish", selection: Binding(
                        get: { drafts.recipeWrite.category },
                        set: { drafts.recipeWrite.category = $0 }
                    )) {
                        Text("Guess from the name").tag(DishCategory?.none)
                        ForEach(DishCategory.allCases, id: \.self) { Text($0.rawValue).tag(DishCategory?.some($0)) }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(kind)
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
                    }
                    .font(bloomBody(14, weight: .semibold))
                    .foregroundStyle(theme.color("deep"))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("Kind of dish, \(kind)")
            }
            .frame(minHeight: 44)

            sectionHeader("Ingredients")
            ForEach(w.ingredients.indices, id: \.self) { idx in
                editableRow(text: bindRow(\.ingredients, idx: idx), placeholder: "1 cup flour", deleteLabel: "Remove ingredient") {
                    removeRow(\.ingredients, at: idx)
                }
            }
            addRow("+ ingredient") { drafts.recipeWrite.ingredients.append("") }

            sectionHeader("Steps")
            ForEach(w.steps.indices, id: \.self) { idx in
                editableRow(text: bindRow(\.steps, idx: idx), placeholder: "what to do", deleteLabel: "Remove step") {
                    removeRow(\.steps, at: idx)
                }
            }
            addRow("+ step") { drafts.recipeWrite.steps.append("") }

            TextField("Notes (storage, swaps, a little love note...)", text: bind(\.notes), prompt: Text("Notes (storage, swaps, a little love note...)").foregroundStyle(theme.color("muted")), axis: .vertical)
                .font(bloomBody(14))
                .foregroundStyle(theme.color("text"))
                .lineLimit(3...6)
                .inputAccessories(bind(\.notes), alignment: .top)
                .padding(.vertical, 8)
                .modifier(FormBox())

            previewCard

            HStack {
                Button("Add to shopping list") {
                    addToList()
                }
                .font(bloomBody(13, weight: .semibold))
                .foregroundStyle(theme.color("deep"))
                Spacer()
                Button {
                    saveRecipe()
                } label: {
                    Text(kitchen.contains(w.savedId) ? "Save changes" : "Save to My Recipes")
                        .font(bloomBody(14, weight: .semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 999).fill(theme.color("primaryStrong")))
                        .foregroundStyle(.white)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            ShareLink(item: previewText) {
                Label("Copy for texting", systemImage: "square.and.arrow.up")
                    .font(bloomBody(13, weight: .medium))
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: theme.radius).fill(theme.color("surface")))
    }

    private var previewText: String {
        var lines: [String] = []
        if !w.name.isEmpty { lines.append(w.name) }
        let meta = [w.serves, w.time].filter { !$0.isEmpty }.joined(separator: " • ")
        if !meta.isEmpty { lines.append(meta) }
        let ing = w.ingredients.filter { !$0.isEmpty }
        if !ing.isEmpty {
            lines.append("")
            lines.append("Ingredients:")
            lines.append(contentsOf: ing.map { "- \($0)" })
        }
        let st = w.steps.filter { !$0.isEmpty }
        if !st.isEmpty {
            lines.append("")
            lines.append("Steps:")
            for (i, s) in st.enumerated() { lines.append("\(i + 1). \(s)") }
        }
        if !w.notes.isEmpty {
            lines.append("")
            lines.append(w.notes)
        }
        return lines.joined(separator: "\n")
    }

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Text preview")
                    .font(bloomBody(11, weight: .semibold))
                    .foregroundStyle(theme.color("muted"))
                Spacer()
                Text("\(previewText.count) chars")
                    .font(bloomBody(11))
                    .foregroundStyle(previewText.count > 1600 ? theme.color("deep") : theme.color("muted"))
            }
            Text(previewText.isEmpty ? "Your recipe preview appears here." : previewText)
                .font(bloomBody(13))
                .foregroundStyle(theme.color("text"))
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(theme.color("surfaceSoft")))
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(bloomBody(13, weight: .semibold))
            .foregroundStyle(theme.color("deep"))
    }

    private func editableRow(text: Binding<String>, placeholder: String, deleteLabel: String, onDelete: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            TextField(placeholder, text: text, prompt: Text(placeholder).foregroundStyle(theme.color("muted")))
                .font(bloomBody(14))
                .foregroundStyle(theme.color("text"))
            // Was 22×22 and 8pt from the field it destroys: a thumb reaching for
            // the text could throw the line away. Full 44pt target, its own gap,
            // and a press she can see before she lets go.
            Button(action: onDelete) {
                Image(systemName: "minus.circle")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(theme.color("muted"))
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(TactilePressStyle(cornerRadius: 22))
            .accessibilityLabel(deleteLabel)
        }
        .modifier(FormBox())
    }

    private func addRow(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(bloomBody(13, weight: .medium))
                .foregroundStyle(theme.color("deep"))
                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(TactilePressStyle(cornerRadius: 10))
    }

    private func bind(_ keyPath: WritableKeyPath<RecipeWriteDraft, String>) -> Binding<String> {
        Binding(
            get: { drafts.recipeWrite[keyPath: keyPath] },
            set: { drafts.recipeWrite[keyPath: keyPath] = $0 }
        )
    }

    /// Text, not a number field: a number field only commits when it loses
    /// focus, so tapping Save straight after typing would drop it.
    private var caloriesText: Binding<String> {
        Binding(
            get: { drafts.recipeWrite.calories.map(String.init) ?? "" },
            set: { drafts.recipeWrite.calories = Int($0.filter(\.isNumber).prefix(5)) }
        )
    }

    private func bindRow(_ keyPath: WritableKeyPath<RecipeWriteDraft, [String]>, idx: Int) -> Binding<String> {
        Binding(
            get: {
                let list = drafts.recipeWrite[keyPath: keyPath]
                return idx < list.count ? list[idx] : ""
            },
            set: { newValue in
                guard idx < drafts.recipeWrite[keyPath: keyPath].count else { return }
                drafts.recipeWrite[keyPath: keyPath][idx] = newValue
            }
        )
    }

    private func removeRow(_ keyPath: WritableKeyPath<RecipeWriteDraft, [String]>, at idx: Int) {
        guard drafts.recipeWrite[keyPath: keyPath].indices.contains(idx) else { return }
        drafts.recipeWrite[keyPath: keyPath].remove(at: idx)
        // One empty row always stays, so the section never collapses to nothing
        // she can tap.
        if drafts.recipeWrite[keyPath: keyPath].isEmpty {
            drafts.recipeWrite[keyPath: keyPath].append("")
        }
    }

    private func addToList() {
        let names = w.ingredients.filter { !$0.isEmpty }
        for ing in names {
            if let parsed = RecipeParse.parseLine(ing) {
                lists.addIngredient(name: parsed.name)
            } else {
                lists.addIngredient(name: ing)
            }
        }
        sound.play("success")
    }

    /// Shown while the page holds a recipe that's already in My Recipes, so she
    /// knows Save updates it, and has a way out to a blank page.
    private var editingBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "book.closed")
                .font(.system(size: 13, weight: .semibold))
            Text("Editing a saved recipe")
                .font(bloomBody(13, weight: .semibold))
            Spacer()
            Button("New recipe") {
                drafts.recipeWrite = RecipeWriteDraft()
                sound.play("modeswitch")
            }
            .font(bloomBody(13, weight: .semibold))
            .frame(minHeight: 44)
        }
        .foregroundStyle(theme.color("deep"))
        .padding(.horizontal, 12)
        .background(RoundedRectangle(cornerRadius: 10).fill(theme.color("surfaceSoft")))
    }

    private func saveRecipe() {
        let trimmed = w.name.trimmingCharacters(in: .whitespacesAndNewlines)
        var recipe = SavedRecipe(
            name: trimmed.isEmpty ? "Untitled" : trimmed,
            serves: w.serves,
            time: w.time,
            ingredients: w.ingredients.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty },
            steps: w.steps.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty },
            notes: w.notes,
            sourceUrl: w.sourceUrl,
            calories: w.calories,
            category: w.category
        )
        if kitchen.contains(w.savedId), let id = w.savedId { recipe.id = id }
        let updated = kitchen.saveRecipe(recipe)
        drafts.recipeWrite.savedId = recipe.id
        sound.play("success")
        ToastCenter.shared.show(
            title: updated ? "Changes saved" : "Saved",
            message: "\(recipe.name) is in My Recipes."
        )
    }
}

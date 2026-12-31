import SwiftUI

enum SubcategoryFormRoute: Identifiable {
    case create(categoryId: String?)
    case edit(Subcategory, category: Category)

    var id: String {
        switch self {
        case .create(let categoryId):
            return "create-\(categoryId ?? "any")"
        case .edit(let subcategory, _):
            return "edit-\(subcategory.id)"
        }
    }
}

private struct SubcategoryColorPreset: Identifiable {
    let name: String
    let hex: String

    var id: String { hex }
    var color: Color { Color(hex: hex) }
}

struct SubcategoryFormView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AuthStore.self) private var auth
    @Environment(NetworkMonitor.self) private var network

    let route: SubcategoryFormRoute
    let categories: [Category]
    let onSaved: (Subcategory) -> Void

    @State private var categoryId: String
    @State private var name: String
    @State private var icon: String
    @State private var color: Color
    @State private var didCustomizeColor: Bool
    @State private var isSaving = false
    @State private var saveError: String?
    @State private var showingEmojiPicker = false

    private let colorPresets: [SubcategoryColorPreset] = [
        SubcategoryColorPreset(name: "Red", hex: "#EF4444"),
        SubcategoryColorPreset(name: "Orange", hex: "#F97316"),
        SubcategoryColorPreset(name: "Amber", hex: "#F59E0B"),
        SubcategoryColorPreset(name: "Green", hex: "#10B981"),
        SubcategoryColorPreset(name: "Teal", hex: "#14B8A6"),
        SubcategoryColorPreset(name: "Blue", hex: "#3B82F6"),
        SubcategoryColorPreset(name: "Indigo", hex: "#6366F1"),
        SubcategoryColorPreset(name: "Purple", hex: "#8B5CF6"),
        SubcategoryColorPreset(name: "Pink", hex: "#EC4899"),
        SubcategoryColorPreset(name: "Slate", hex: "#64748B"),
    ]

    init(
        route: SubcategoryFormRoute,
        categories: [Category],
        onSaved: @escaping (Subcategory) -> Void
    ) {
        self.route = route
        self.categories = categories
        self.onSaved = onSaved

        switch route {
        case .create(let categoryId):
            let resolvedId = categoryId ?? categories.first?.id ?? ""
            let parent = categories.first { $0.id == resolvedId }
            _categoryId = State(initialValue: resolvedId)
            _name = State(initialValue: "")
            _icon = State(initialValue: "")
            _color = State(initialValue: parent?.displayColor ?? TransactionType.expense.defaultCategoryColor)
            _didCustomizeColor = State(initialValue: false)
        case .edit(let subcategory, let category):
            _categoryId = State(initialValue: subcategory.categoryId)
            _name = State(initialValue: subcategory.name)
            _icon = State(initialValue: subcategory.icon ?? "")
            if let hex = subcategory.color?.trimmedNilIfEmpty {
                _color = State(initialValue: Color(hex: hex, fallback: category.displayColor.hexString() ?? "#6366F1"))
            } else {
                _color = State(initialValue: category.displayColor)
            }
            _didCustomizeColor = State(initialValue: true)
        }
    }

    private var editingSubcategory: Subcategory? {
        if case .edit(let subcategory, _) = route {
            return subcategory
        }
        return nil
    }

    private var isEditing: Bool {
        editingSubcategory != nil
    }

    private var isOffline: Bool {
        !network.isConnected
    }

    private var sortedCategories: [Category] {
        categories.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private var selectedCategory: Category? {
        categories.first { $0.id == categoryId }
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedIcon: String {
        icon.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var previewEmoji: String {
        trimmedIcon.isEmpty ? (selectedCategory?.displayEmoji ?? "🏷️") : trimmedIcon
    }

    private var canSave: Bool {
        !trimmedName.isEmpty && !categoryId.isEmpty && !isSaving && !isOffline
    }

    var body: some View {
        NavigationStack {
            Form {
                statusSections
                detailsSection
                previewSection
                iconSection
                colorSection
            }
            .scrollContentBackground(.hidden)
            .background(LiquidBackground())
            .navigationTitle(isEditing ? "Edit Subcategory" : "New Subcategory")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                    .disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await save() }
                    } label: {
                        if isSaving {
                            ProgressView()
                                .accessibilityHidden(true)
                        } else {
                            Text("Save")
                        }
                    }
                    .disabled(!canSave)
                    .accessibilityLabel("Save subcategory")
                    .accessibilityValue(isSaving ? "Saving" : "")
                }
            }
            .interactiveDismissDisabled(isSaving)
            .onChange(of: categoryId) { _, _ in
                guard !isEditing, !didCustomizeColor, let selectedCategory else { return }
                color = selectedCategory.displayColor
            }
            .onChange(of: saveError) { _, message in
                guard let message else { return }
                AccessibilityNotification.Announcement(message).post()
            }
            .sheet(isPresented: $showingEmojiPicker) {
                EmojiPickerView(selectedEmoji: icon) { emoji in
                    icon = emoji
                }
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
        }
    }

    @ViewBuilder
    private var statusSections: some View {
        if isOffline {
            Section {
                OfflineBanner(
                    message: "You're offline. Connect to the internet to save this subcategory."
                )
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
        }

        if let saveError {
            Section {
                ErrorBanner(message: saveError)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            }
        }
    }

    private var detailsSection: some View {
        Section("Subcategory") {
            TextField("e.g. Eating Out", text: $name)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .accessibilityLabel("Subcategory name")
                .onChange(of: name) { _, value in
                    if value.count > 80 {
                        name = String(value.prefix(80))
                    }
                }

            if isEditing {
                LabeledContent("Parent category") {
                    Text(selectedCategory.map { "\($0.name) (\($0.resolvedType.label))" } ?? "Category")
                }
                .accessibilityElement(children: .combine)
            } else {
                Picker("Parent category", selection: $categoryId) {
                    ForEach(sortedCategories) { category in
                        Text("\(category.name) (\(category.resolvedType.label))")
                            .tag(category.id)
                    }
                }
                .accessibilityLabel("Parent category")
            }
        }
    }

    private var previewSection: some View {
        Section("Preview") {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(color.opacity(0.16))
                        .frame(width: 44, height: 44)
                    Text(previewEmoji)
                        .font(.system(size: 21))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(trimmedName.isEmpty ? "Subcategory name" : trimmedName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(trimmedName.isEmpty ? .secondary : .primary)
                        .lineLimit(1)
                    if let selectedCategory {
                        Text(selectedCategory.name)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                "Preview, \(trimmedName.isEmpty ? "subcategory name" : trimmedName), \(previewEmoji)"
            )
        }
    }

    private var iconSection: some View {
        Section {
            HStack(spacing: 10) {
                TextField("Type or paste emoji", text: $icon)
                    .font(.title3)
                    .accessibilityLabel("Subcategory emoji, optional")
                    .onChange(of: icon) { _, value in
                        if value.count > 4 {
                            icon = String(value.prefix(4))
                        }
                    }

                if !icon.isEmpty {
                    Button("Clear") {
                        icon = ""
                    }
                    .font(.footnote.weight(.semibold))
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Clear emoji")
                }

                Button {
                    showingEmojiPicker = true
                } label: {
                    Label("Browse", systemImage: "face.smiling")
                        .font(.footnote.weight(.semibold))
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Browse all emojis")
            }
        } header: {
            Text("Icon")
        } footer: {
            Text("Browse and search the full emoji set, or type/paste a custom emoji. Leave empty to use the parent category's icon.")
        }
    }

    private var colorSection: some View {
        Section("Color") {
            ColorPicker(
                "Custom color",
                selection: Binding(
                    get: { color },
                    set: { newValue in
                        color = newValue
                        didCustomizeColor = true
                    }
                ),
                supportsOpacity: false
            )

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(colorPresets) { preset in
                        let selected = isColorSelected(preset)
                        Button {
                            color = preset.color
                            didCustomizeColor = true
                        } label: {
                            Circle()
                                .fill(preset.color)
                                .frame(width: 30, height: 30)
                                .overlay(
                                    Circle()
                                        .strokeBorder(
                                            Color.primary.opacity(selected ? 0.9 : 0.12),
                                            lineWidth: selected ? 2 : 1
                                        )
                                        .padding(-4)
                                )
                                .frame(width: 40, height: 40)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(preset.name)
                        .accessibilityAddTraits(selected ? [.isSelected] : [])
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func isColorSelected(_ preset: SubcategoryColorPreset) -> Bool {
        color.hexString()?.lowercased() == preset.hex.lowercased()
    }

    private func save() async {
        let name = trimmedName
        guard !name.isEmpty, !categoryId.isEmpty, canSave else { return }

        isSaving = true
        saveError = nil
        defer { isSaving = false }

        let fallbackHex = selectedCategory?.displayColor.hexString() ?? "#6366F1"
        let hex = color.hexString() ?? fallbackHex
        let icon = trimmedIcon

        do {
            let saved: Subcategory
            if let subcategory = editingSubcategory {
                saved = try await auth.api.updateSubcategory(
                    id: subcategory.id,
                    name: name,
                    color: hex,
                    icon: icon
                )
            } else {
                saved = try await auth.api.createSubcategory(
                    categoryId: categoryId,
                    name: name,
                    color: hex,
                    icon: icon
                )
            }
            onSaved(saved)
            dismiss()
        } catch {
            saveError = error.localizedDescription
        }
    }
}

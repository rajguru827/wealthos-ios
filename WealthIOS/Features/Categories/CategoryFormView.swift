import SwiftUI

enum CategoryFormRoute: Identifiable {
    case create
    case edit(Category)

    var id: String {
        switch self {
        case .create: return "create"
        case .edit(let category): return category.id
        }
    }
}

private struct CategoryColorPreset: Identifiable {
    let name: String
    let hex: String

    var id: String { hex }
    var color: Color { Color(hex: hex) }
}

struct CategoryFormView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AuthStore.self) private var auth
    @Environment(NetworkMonitor.self) private var network

    let route: CategoryFormRoute
    let onSaved: (Category) -> Void

    @State private var name: String
    @State private var type: TransactionType
    @State private var icon: String
    @State private var color: Color
    @State private var didCustomizeColor: Bool
    @State private var isSaving = false
    @State private var saveError: String?
    @State private var showingEmojiPicker = false

    private let colorPresets: [CategoryColorPreset] = [
        CategoryColorPreset(name: "Red", hex: "#EF4444"),
        CategoryColorPreset(name: "Orange", hex: "#F97316"),
        CategoryColorPreset(name: "Amber", hex: "#F59E0B"),
        CategoryColorPreset(name: "Green", hex: "#10B981"),
        CategoryColorPreset(name: "Teal", hex: "#14B8A6"),
        CategoryColorPreset(name: "Blue", hex: "#3B82F6"),
        CategoryColorPreset(name: "Indigo", hex: "#6366F1"),
        CategoryColorPreset(name: "Purple", hex: "#8B5CF6"),
        CategoryColorPreset(name: "Pink", hex: "#EC4899"),
        CategoryColorPreset(name: "Slate", hex: "#64748B"),
    ]

    init(route: CategoryFormRoute, onSaved: @escaping (Category) -> Void) {
        self.route = route
        self.onSaved = onSaved

        switch route {
        case .create:
            _name = State(initialValue: "")
            _type = State(initialValue: .expense)
            _icon = State(initialValue: "")
            _color = State(initialValue: TransactionType.expense.defaultCategoryColor)
            _didCustomizeColor = State(initialValue: false)
        case .edit(let category):
            _name = State(initialValue: category.name)
            _type = State(initialValue: category.resolvedType)
            _icon = State(initialValue: category.icon ?? "")
            _color = State(initialValue: category.displayColor)
            _didCustomizeColor = State(initialValue: true)
        }
    }

    private var editingCategory: Category? {
        if case .edit(let category) = route {
            return category
        }
        return nil
    }

    private var isEditing: Bool {
        editingCategory != nil
    }

    private var isOffline: Bool {
        !network.isConnected
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedIcon: String {
        icon.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var previewEmoji: String {
        trimmedIcon.isEmpty ? type.defaultCategoryEmoji : trimmedIcon
    }

    private var canSave: Bool {
        !trimmedName.isEmpty && !isSaving && !isOffline
    }

    var body: some View {
        NavigationStack {
            Form {
                if isOffline {
                    Section {
                        OfflineBanner(
                            message: "You're offline. Connect to the internet to save this category."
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

                Section("Category") {
                    TextField("e.g. Groceries", text: $name)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .accessibilityLabel("Category name")
                        .onChange(of: name) { _, value in
                            if value.count > 80 {
                                name = String(value.prefix(80))
                            }
                        }

                    Picker("Type", selection: $type) {
                        ForEach([TransactionType.expense, .income, .transfer]) { item in
                            Text(item.label).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityLabel("Category type")
                }

                Section("Preview") {
                    previewRow
                }

                Section {
                    HStack(spacing: 10) {
                        TextField("Type or paste emoji", text: $icon)
                            .font(.title3)
                            .accessibilityLabel("Category emoji, optional")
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
                    Text("Browse and search the full emoji set, or type/paste a custom emoji. Leave empty to use the default.")
                }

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
            .scrollContentBackground(.hidden)
            .background(LiquidBackground())
            .navigationTitle(isEditing ? "Edit Category" : "New Category")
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
                    .accessibilityLabel("Save category")
                    .accessibilityValue(isSaving ? "Saving" : "")
                }
            }
            .interactiveDismissDisabled(isSaving)
            .onChange(of: type) { _, newType in
                if !isEditing && !didCustomizeColor {
                    color = newType.defaultCategoryColor
                }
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

    private var previewRow: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(color.opacity(0.16))
                    .frame(width: 44, height: 44)
                Text(previewEmoji)
                    .font(.system(size: 21))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(trimmedName.isEmpty ? "Category name" : trimmedName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(trimmedName.isEmpty ? .secondary : .primary)
                    .lineLimit(1)
                Text(type.label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview, \(type.label), \(previewEmoji)")
    }

    private func isColorSelected(_ preset: CategoryColorPreset) -> Bool {
        color.hexString()?.lowercased() == preset.hex.lowercased()
    }

    private func save() async {
        let name = trimmedName
        guard !name.isEmpty, canSave else { return }

        isSaving = true
        saveError = nil
        defer { isSaving = false }

        let hex = color.hexString() ?? type.defaultCategoryHex
        let icon = trimmedIcon

        do {
            let saved: Category
            if let category = editingCategory {
                saved = try await auth.api.updateCategory(
                    id: category.id,
                    name: name,
                    type: type,
                    color: hex,
                    icon: icon
                )
            } else {
                saved = try await auth.api.createCategory(
                    name: name,
                    type: type,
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

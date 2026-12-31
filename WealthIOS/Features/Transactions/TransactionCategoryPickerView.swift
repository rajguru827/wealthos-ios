import SwiftUI

struct TransactionCategoryPickerView: View {
    @Environment(\.dismiss) private var dismiss

    let categories: [Category]
    let subcategories: [Subcategory]
    let selectedCategoryId: String
    let selectedSubcategory: String
    let onSelect: (String?, String?) -> Void

    private var sortedCategories: [Category] {
        categories.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    var body: some View {
        List {
            Section {
                Button {
                    select(categoryId: nil, subcategory: nil)
                } label: {
                    HStack {
                        Label("None", systemImage: "circle.slash")
                        Spacer()
                        if selectedCategoryId.isEmpty {
                            selectedIndicator
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(selectedCategoryId.isEmpty ? "Selected" : "")

                if categories.isEmpty {
                    Text("No categories available.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(sortedCategories) { category in
                        Button {
                            select(categoryId: category.id, subcategory: nil)
                        } label: {
                            CategoryChoiceRow(
                                category: category,
                                isSelected: selectedCategoryId == category.id &&
                                    selectedSubcategory.isEmpty
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(category.name)
                        .accessibilityValue(
                            selectedCategoryId == category.id && selectedSubcategory.isEmpty
                                ? "Selected"
                                : ""
                        )

                        ForEach(subcategories(for: category)) { subcategory in
                            Button {
                                select(categoryId: category.id, subcategory: subcategory.name)
                            } label: {
                                SubcategoryChoiceRow(
                                    subcategory: subcategory,
                                    parent: category,
                                    isSelected: selectedCategoryId == category.id &&
                                        selectedSubcategory.caseInsensitiveCompare(subcategory.name) == .orderedSame
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(subcategory.name), subcategory of \(category.name)")
                            .accessibilityValue(
                                selectedCategoryId == category.id &&
                                    selectedSubcategory.caseInsensitiveCompare(subcategory.name) == .orderedSame
                                    ? "Selected"
                                    : ""
                            )
                        }
                    }
                }
            } header: {
                Text("Choose a category")
            } footer: {
                Text("Select a category, or choose one of its subcategories.")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(LiquidBackground())
        .navigationTitle("Category")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var selectedIndicator: some View {
        Image(systemName: "checkmark.circle.fill")
            .foregroundStyle(.indigo)
            .accessibilityHidden(true)
    }

    private func subcategories(for category: Category) -> [Subcategory] {
        subcategories
            .filter { $0.categoryId == category.id }
            .sorted {
                $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
    }

    private func select(categoryId: String?, subcategory: String?) {
        onSelect(categoryId, subcategory)
        dismiss()
    }
}

private struct CategoryChoiceRow: View {
    let category: Category
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(category.displayColor.opacity(0.16))
                .frame(width: 36, height: 36)
                .overlay {
                    Text(category.displayEmoji)
                        .font(.system(size: 18))
                }
                .accessibilityHidden(true)

            Text(category.name)
                .font(.body)
                .foregroundStyle(.primary)

            Spacer(minLength: 8)

            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.indigo)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(Rectangle())
    }
}

private struct SubcategoryChoiceRow: View {
    let subcategory: Subcategory
    let parent: Category
    let isSelected: Bool

    private var color: Color {
        guard let hex = subcategory.color?.trimmedNilIfEmpty else {
            return parent.displayColor
        }
        return Color(
            hex: hex,
            fallback: parent.displayColor.hexString() ?? "#6366F1"
        )
    }

    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 1)
                .fill(Color.secondary.opacity(0.2))
                .frame(width: 2, height: 26)
                .padding(.leading, 22)
                .accessibilityHidden(true)

            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(color.opacity(0.16))
                .frame(width: 30, height: 30)
                .overlay {
                    if let emoji = subcategory.displayEmoji {
                        Text(emoji)
                            .font(.system(size: 16))
                    } else {
                        Circle()
                            .fill(color)
                            .frame(width: 8, height: 8)
                    }
                }
                .accessibilityHidden(true)

            Text(subcategory.name)
                .font(.subheadline)
                .foregroundStyle(.primary)

            Spacer(minLength: 8)

            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.indigo)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(Rectangle())
    }
}

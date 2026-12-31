import Foundation
import Observation
import SwiftUI

extension TransactionType {
    var defaultCategoryEmoji: String {
        switch self {
        case .expense: return "💸"
        case .income: return "💰"
        case .transfer: return "🔁"
        }
    }

    var defaultCategoryHex: String {
        switch self {
        case .expense: return "#EF4444"
        case .income: return "#10B981"
        case .transfer: return "#6366F1"
        }
    }

    var defaultCategoryColor: Color {
        Color(hex: defaultCategoryHex)
    }

    var categoryTint: Color {
        switch self {
        case .expense: return .red
        case .income: return .green
        case .transfer: return .indigo
        }
    }
}

extension Category {
    var displayEmoji: String {
        if let icon = icon?.trimmedNilIfEmpty {
            return icon
        }
        return resolvedType.defaultCategoryEmoji
    }

    var displayColor: Color {
        if let color = color?.trimmedNilIfEmpty {
            return Color(hex: color, fallback: resolvedType.defaultCategoryHex)
        }
        return resolvedType.defaultCategoryColor
    }
}

enum CategoryFilter: String, CaseIterable, Identifiable {
    case all
    case expense
    case income
    case transfer

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: return "All"
        case .expense: return "Expense"
        case .income: return "Income"
        case .transfer: return "Transfer"
        }
    }

    var type: TransactionType? {
        switch self {
        case .all: return nil
        case .expense: return .expense
        case .income: return .income
        case .transfer: return .transfer
        }
    }
}

struct CategorySection: Identifiable {
    let type: TransactionType
    let items: [Category]

    var id: TransactionType { type }
}

@MainActor
@Observable
final class CategoriesViewModel {
    var categories: [Category] = []
    var usage: [String: CategoryUsage] = [:]
    var subcategories: [Subcategory] = []
    var subcategoryUsage: [String: Int] = [:]
    var isLoading = false
    var errorMessage: String?

    private let typeOrder: [TransactionType] = [.expense, .income, .transfer]

    func usage(for category: Category) -> CategoryUsage? {
        usage[category.id]
    }

    func subcategories(for category: Category) -> [Subcategory] {
        subcategories
            .filter { $0.categoryId == category.id }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func subcategoryCount(for category: Category) -> Int {
        subcategories.reduce(0) { $0 + ($1.categoryId == category.id ? 1 : 0) }
    }

    func subcategoryUsageCount(for subcategory: Subcategory) -> Int {
        let key = SubcategoryUsage.usageKey(
            categoryId: subcategory.categoryId,
            name: subcategory.name
        )
        return subcategoryUsage[key] ?? 0
    }

    func subcategoryUsageText(for subcategory: Subcategory) -> String {
        let count = subcategoryUsageCount(for: subcategory)
        guard count > 0 else { return "Unused" }
        return "\(count) transaction\(count == 1 ? "" : "s")"
    }

    func filtered(by filter: CategoryFilter) -> [Category] {
        guard let type = filter.type else { return categories }
        return categories.filter { $0.resolvedType == type }
    }

    func sections(for filter: CategoryFilter) -> [CategorySection] {
        let visibleCategories = filtered(by: filter)
        let groupedCategories = Dictionary(grouping: visibleCategories, by: \.resolvedType)
        return typeOrder.compactMap { type in
            guard filter.type == nil || filter.type == type else { return nil }
            let items = (groupedCategories[type] ?? [])
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            return items.isEmpty ? nil : CategorySection(type: type, items: items)
        }
    }

    func count(for filter: CategoryFilter) -> Int {
        filtered(by: filter).count
    }

    func load(using api: APIClient) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            async let categoriesRequest = api.categories()
            async let subcategoriesRequest = api.subcategories()
            async let usageRequest = api.categoryUsage()
            async let subcategoryUsageRequest = api.subcategoryUsage()
            let loadedCategories = try await categoriesRequest
            let loadedSubcategories = try await subcategoriesRequest
            let loadedUsage = try? await usageRequest
            let loadedSubcategoryUsage = try? await subcategoryUsageRequest
            categories = loadedCategories
            subcategories = loadedSubcategories
            usage = Dictionary(
                uniqueKeysWithValues: (loadedUsage ?? []).map { ($0.categoryId, $0) }
            )
            applySubcategoryUsage(loadedSubcategoryUsage ?? [])
        } catch is CancellationError {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func upsert(_ category: Category) {
        if let index = categories.firstIndex(where: { $0.id == category.id }) {
            categories[index] = category
        } else {
            categories.append(category)
        }
        errorMessage = nil
        NotificationCenter.default.post(name: .categoriesChanged, object: category)
    }

    func delete(_ category: Category, using api: APIClient) async throws {
        try await api.deleteCategory(id: category.id)
        categories.removeAll { $0.id == category.id }
        subcategories.removeAll { $0.categoryId == category.id }
        usage[category.id] = nil
        errorMessage = nil
        NotificationCenter.default.post(name: .categoriesChanged, object: category)
    }

    func upsertSubcategory(_ subcategory: Subcategory) {
        if let index = subcategories.firstIndex(where: { $0.id == subcategory.id }) {
            subcategories[index] = subcategory
        } else {
            subcategories.append(subcategory)
        }
        errorMessage = nil
        NotificationCenter.default.post(name: .categoriesChanged, object: subcategory)
    }

    func deleteSubcategory(_ subcategory: Subcategory, using api: APIClient) async throws {
        try await api.deleteSubcategory(id: subcategory.id)
        subcategories.removeAll { $0.id == subcategory.id }
        let key = SubcategoryUsage.usageKey(
            categoryId: subcategory.categoryId,
            name: subcategory.name
        )
        subcategoryUsage[key] = nil
        errorMessage = nil
        NotificationCenter.default.post(name: .categoriesChanged, object: subcategory)
    }

    func refreshSubcategories(using api: APIClient) async {
        do {
            async let listRequest = api.subcategories()
            async let usageRequest = api.subcategoryUsage()
            let loadedSubcategories = try await listRequest
            let loadedUsage = try await usageRequest
            subcategories = loadedSubcategories
            applySubcategoryUsage(loadedUsage)
        } catch is CancellationError {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func syncSubcategories(using api: APIClient) async throws -> Int {
        let created = try await api.syncSubcategories()
        await refreshSubcategories(using: api)
        errorMessage = nil
        NotificationCenter.default.post(name: .categoriesChanged, object: nil)
        return created
    }

    private func applySubcategoryUsage(_ entries: [SubcategoryUsage]) {
        var map: [String: Int] = [:]
        for entry in entries {
            map[SubcategoryUsage.usageKey(categoryId: entry.categoryId, name: entry.name)] =
                entry.transactions
        }
        subcategoryUsage = map
    }
}

import Foundation
import Observation

enum TransactionFilter: String, CaseIterable, Identifiable {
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

struct TransactionDaySection: Identifiable {
    let day: Date
    let items: [Transaction]

    var id: Date { day }
}

@MainActor
@Observable
final class TransactionsViewModel {
    var transactions: [Transaction] = []
    private(set) var categories: [Category] = []
    var total = 0
    var filter: TransactionFilter = .all
    var isLoading = false
    var errorMessage: String?
    private var loadedFilter: TransactionFilter?
    private var didLoadCategories = false

    func categoryEmoji(for id: String?) -> String? {
        guard let id else { return nil }
        return categories.first { $0.id == id }?.displayEmoji
    }

    func invalidateCategories() {
        didLoadCategories = false
        categories = []
    }

    var groupedSections: [TransactionDaySection] {
        let calendar = WealthCalendar.utc
        let grouped = Dictionary(grouping: transactions) { transaction in
            calendar.startOfDay(for: transaction.date)
        }
        return grouped.keys.sorted(by: >).map { day in
            let items = grouped[day, default: []].sorted { $0.date > $1.date }
            return TransactionDaySection(day: day, items: items)
        }
    }

    func load(using api: APIClient) async {
        let targetFilter = filter
        if loadedFilter != targetFilter {
            // Don't show results from a previous filter while the new one loads.
            transactions = []
            total = 0
        }
        isLoading = true
        errorMessage = nil
        defer {
            if filter == targetFilter {
                isLoading = false
            }
        }

        do {
            async let categoriesRequest = didLoadCategories ? nil : try? await api.categories()
            let response = try await api.transactions(type: targetFilter.type)
            guard filter == targetFilter else { return }
            if let fetchedCategories = await categoriesRequest {
                categories = fetchedCategories
                didLoadCategories = true
            }
            guard filter == targetFilter else { return }
            transactions = response.transactions
            total = response.total
            loadedFilter = targetFilter
        } catch is CancellationError {
            return
        } catch {
            guard filter == targetFilter else { return }
            errorMessage = error.localizedDescription
        }
    }

    func delete(_ transaction: Transaction, using api: APIClient) async {
        do {
            try await api.deleteTransaction(id: transaction.id)
            transactions.removeAll { $0.id == transaction.id }
            total = max(0, total - 1)
            errorMessage = nil
            NotificationCenter.default.post(
                name: .transactionsChanged,
                object: nil,
                userInfo: ["action": "deleted"]
            )
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

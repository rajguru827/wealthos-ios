import Foundation

enum AccountType: String, CaseIterable, Identifiable {
    case bank
    case creditCard = "credit_card"
    case wallet
    case cash
    case investment

    var id: String { rawValue }
}

struct Account: Decodable, Identifiable, Equatable {
    let id: String
    let name: String
    let type: String
    let balance: Int
    let currency: String?
    let isActive: Bool?
    let bank: String?
    let mask: String?
    let role: String?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case name
        case type
        case balance
        case currency
        case isActive
        case bank
        case mask
        case role
    }

    var accountType: AccountType {
        AccountType(rawValue: type) ?? .bank
    }

    var isEnabled: Bool {
        isActive ?? true
    }
}

struct AccountsResponse: Decodable {
    let accounts: [Account]
}

struct AccountResponse: Decodable {
    let account: Account
}

struct CreateAccountRequest: Encodable {
    let name: String
    let type: String
    let bank: String?
    let mask: String?
    let role: String?
    let balance: Int
}

struct UpdateAccountRequest: Encodable {
    let name: String
    let type: String
    let bank: String
    let mask: String
    let role: String
}

struct Category: Decodable, Identifiable, Equatable {
    let id: String
    let name: String
    let type: String
    let color: String?
    let icon: String?
    let isSystem: Bool?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case name
        case type
        case color
        case icon
        case isSystem
    }

    var transactionType: TransactionType? {
        TransactionType(rawValue: type)
    }

    var resolvedType: TransactionType {
        transactionType ?? .expense
    }
}

struct CategoriesResponse: Decodable {
    let categories: [Category]
}

struct CategoryResponse: Decodable {
    let category: Category
}

struct CategoryRequest: Encodable {
    let name: String
    let type: String
    let color: String
    let icon: String
}

struct CategoryUsage: Decodable, Identifiable, Equatable {
    let categoryId: String
    let transactions: Int
    let budgets: Int
    let rules: Int

    var id: String { categoryId }

    var total: Int {
        transactions + budgets + rules
    }

    var isInUse: Bool {
        total > 0
    }

    /// Human-readable breakdown, e.g. "3 transactions · 1 budget".
    var summary: String {
        var parts: [String] = []
        if transactions > 0 {
            parts.append("\(transactions) transaction\(transactions == 1 ? "" : "s")")
        }
        if budgets > 0 {
            parts.append("\(budgets) budget\(budgets == 1 ? "" : "s")")
        }
        if rules > 0 {
            parts.append("\(rules) rule\(rules == 1 ? "" : "s")")
        }
        return parts.isEmpty ? "Not in use" : parts.joined(separator: " · ")
    }

    var blockingMessage: String {
        guard isInUse else { return "" }
        return "This category is still used by \(summary). Reassign or delete those first."
    }
}

struct CategoryUsageResponse: Decodable {
    let usage: [CategoryUsage]
}

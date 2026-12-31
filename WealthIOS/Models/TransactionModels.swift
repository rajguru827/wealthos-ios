import Foundation

enum TransactionType: String, Codable, CaseIterable, Identifiable {
    case income
    case expense
    case transfer

    var id: String { rawValue }

    var label: String {
        switch self {
        case .income: return "Income"
        case .expense: return "Expense"
        case .transfer: return "Transfer"
        }
    }
}

struct TransactionAccountRef: Decodable, Equatable {
    let id: String
    let name: String
    let type: String?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case name
        case type
    }

    init(from decoder: Decoder) throws {
        if let single = try? decoder.singleValueContainer(),
           let stringId = try? single.decode(String.self) {
            self.id = stringId
            self.name = "Account"
            self.type = nil
            return
        }

        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.name = (try? container.decode(String.self, forKey: .name)) ?? "Account"
        self.type = try? container.decodeIfPresent(String.self, forKey: .type)
    }
}

struct TransactionCategoryRef: Decodable, Equatable {
    let id: String
    let name: String
    let color: String?
    let icon: String?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case name
        case color
        case icon
    }

    init(from decoder: Decoder) throws {
        if let single = try? decoder.singleValueContainer(),
           let stringId = try? single.decode(String.self) {
            self.id = stringId
            self.name = "Category"
            self.color = nil
            self.icon = nil
            return
        }

        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.name = (try? container.decode(String.self, forKey: .name)) ?? "Category"
        self.color = try? container.decodeIfPresent(String.self, forKey: .color)
        self.icon = try? container.decodeIfPresent(String.self, forKey: .icon)
    }
}

struct Transaction: Decodable, Identifiable, Equatable {
    let id: String
    let date: Date
    let amount: Int
    let type: TransactionType
    let account: TransactionAccountRef
    let toAccount: TransactionAccountRef?
    let category: TransactionCategoryRef?
    let description: String?
    let subCategory: String?
    let tags: [String]?
    let isRecurring: Bool?
    let createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case date
        case amount
        case type
        case account = "accountId"
        case toAccount = "toAccountId"
        case category = "categoryId"
        case description
        case subCategory
        case tags
        case isRecurring
        case createdAt
    }
}

struct TransactionsResponse: Decodable {
    let transactions: [Transaction]
    let total: Int
}

struct CreateTransactionResponse: Decodable {
    let transaction: Transaction
}

struct DeleteTransactionResponse: Decodable {
    let success: Bool
}

struct CreateTransactionRequest: Encodable {
    let accountId: String
    let toAccountId: String?
    let date: String
    let amount: Int
    let type: String
    let categoryId: String?
    let subCategory: String?
    let description: String?
}

struct UpdateTransactionRequest: Encodable {
    let accountId: String
    let toAccountId: String?
    let date: String
    let amount: Int
    let type: String
    let categoryId: String?
    let subCategory: String?
    let description: String?

    enum CodingKeys: String, CodingKey {
        case accountId
        case toAccountId
        case date
        case amount
        case type
        case categoryId
        case subCategory
        case description
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(accountId, forKey: .accountId)
        try container.encode(toAccountId, forKey: .toAccountId)
        try container.encode(date, forKey: .date)
        try container.encode(amount, forKey: .amount)
        try container.encode(type, forKey: .type)
        try container.encode(categoryId, forKey: .categoryId)
        try container.encode(subCategory, forKey: .subCategory)
        try container.encode(description, forKey: .description)
    }
}

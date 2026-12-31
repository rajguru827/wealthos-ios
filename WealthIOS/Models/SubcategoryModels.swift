import SwiftUI

struct Subcategory: Decodable, Identifiable, Equatable {
    let id: String
    let categoryId: String
    let name: String
    let color: String?
    let icon: String?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case categoryId
        case name
        case color
        case icon
    }

    var displayEmoji: String? {
        icon?.trimmedNilIfEmpty
    }

    var displayColor: Color {
        if let color = color?.trimmedNilIfEmpty {
            return Color(hex: color)
        }
        return .indigo
    }
}

struct SubcategoriesResponse: Decodable {
    let subcategories: [Subcategory]
}

struct SubcategoryResponse: Decodable {
    let subcategory: Subcategory
}

struct SubcategoryUsage: Decodable, Identifiable, Equatable {
    let categoryId: String
    let name: String
    let transactions: Int

    var id: String {
        Self.usageKey(categoryId: categoryId, name: name)
    }

    static func usageKey(categoryId: String, name: String) -> String {
        "\(categoryId)|\(name.lowercased())"
    }
}

struct SubcategoryUsageResponse: Decodable {
    let usage: [SubcategoryUsage]
}

struct CreateSubcategoryRequest: Encodable {
    let categoryId: String
    let name: String
    let color: String
    let icon: String
}

struct UpdateSubcategoryRequest: Encodable {
    let name: String
    let color: String
    let icon: String
}

struct SyncSubcategoriesResponse: Decodable {
    let created: Int
}

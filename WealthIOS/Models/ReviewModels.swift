import Foundation

struct MonthlyReview: Decodable {
    let month: String
    let generatedAt: Date
    let cashflow: ReviewCashflow
    let previous: ReviewPrevious
    let change: ReviewChange
    let netWorth: ReviewNetWorth
    let topCategories: [ReviewCategoryRow]
    let uncategorized: ReviewUncategorized
    let highlights: [String]
    let tasks: [ReviewTask]
}

struct ReviewCashflow: Decodable {
    let income: Int
    let outflow: Int
    let surplus: Int
    let savingsRate: Double
    let txCount: Int
}

struct ReviewPrevious: Decodable {
    let month: String
    let income: Int
    let outflow: Int
    let surplus: Int
    let savingsRate: Double
}

struct ReviewChange: Decodable {
    let income: Int
    let outflow: Int
    let surplus: Int
    let savingsRate: Double
}

struct ReviewNetWorth: Decodable {
    let latest: ReviewNetWorthSnapshot?
    let previous: ReviewNetWorthSnapshot?
    let snapshotCount: Int
    let change: Int?
    let changePct: Double?
}

struct ReviewNetWorthSnapshot: Decodable {
    let date: Date
    let total: Int
}

struct ReviewCategoryRow: Decodable {
    let name: String
    let amount: Int
    let previousAmount: Int
    let change: Int
}

struct ReviewUncategorized: Decodable {
    let count: Int
    let amount: Int
}

enum ReviewSeverity: String, Decodable {
    case critical
    case warning
    case info
}

struct ReviewTask: Decodable, Identifiable {
    let id: String
    let title: String
    let detail: String
    let severity: ReviewSeverity
    let category: String
    let actionLabel: String
    let route: String
}

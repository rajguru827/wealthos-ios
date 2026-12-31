import Foundation

enum MoneyFormatter {
    static func currency(_ paise: Int, currencyCode: String = "INR", signed: Bool = false) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currencyCode
        formatter.locale = Locale.current
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = 0

        let amount = NSDecimalNumber(value: abs(paise)).dividing(by: NSDecimalNumber(value: 100))
        let formatted = formatter.string(from: amount) ?? "\(currencyCode) \(amount)"

        if paise < 0 { return "−\(formatted)" }
        if signed && paise > 0 { return "+\(formatted)" }
        return formatted
    }

    static func transactionAmount(_ transaction: Transaction) -> String {
        let amount = currency(transaction.amount)
        switch transaction.type {
        case .income:
            return "+\(amount)"
        case .expense:
            return "−\(amount)"
        case .transfer:
            return amount
        }
    }
}

enum AmountParser {
    static func paise(from input: String) -> Int? {
        let cleaned = input
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ",", with: ".")
        guard !cleaned.isEmpty,
              let decimal = Decimal(string: cleaned, locale: Locale(identifier: "en_US_POSIX")),
              decimal >= 0 else {
            return nil
        }

        var value = decimal * 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &value, 0, .plain)
        let number = NSDecimalNumber(decimal: rounded)
        let result = number.intValue
        guard result <= 1_000_000_000_000 else { return nil }
        return result
    }
}

extension String {
    var trimmedNilIfEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

import Foundation

private enum DateFormatterCache {
    private static let formatters = NSCache<NSString, DateFormatter>()

    static func formatter(
        template: String,
        locale: Locale = .current,
        timeZone: TimeZone = .current
    ) -> DateFormatter {
        let key = "\(locale.identifier)|\(timeZone.identifier)|\(template)" as NSString
        if let formatter = formatters.object(forKey: key) {
            return formatter
        }

        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.setLocalizedDateFormatFromTemplate(template)
        formatters.setObject(formatter, forKey: key)
        return formatter
    }
}

enum WealthDate {
    private static let fractionalFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let standardFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    private static let apiFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    static func parseISO(_ value: String) -> Date? {
        if let date = fractionalFormatter.date(from: value) { return date }
        if let date = standardFormatter.date(from: value) { return date }
        return dayFormatter.date(from: value)
    }

    static func apiDateString(from date: Date) -> String {
        apiFormatter.string(from: date)
    }
}

enum WealthCalendar {
    static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }()
}

enum MonthKey {
    static func key(for date: Date) -> String {
        let components = Calendar.current.dateComponents([.year, .month], from: date)
        let year = components.year ?? 0
        let month = components.month ?? 0
        return String(format: "%04d-%02d", year, month)
    }

    static func date(from key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return nil }
        var components = DateComponents()
        components.year = parts[0]
        components.month = parts[1]
        components.day = 1
        return Calendar.current.date(from: components)
    }

    static func shifting(_ key: String, by months: Int) -> String {
        guard let base = date(from: key),
              let shifted = Calendar.current.date(byAdding: .month, value: months, to: base) else {
            return key
        }
        return self.key(for: shifted)
    }

    static func label(_ key: String) -> String {
        guard let date = date(from: key) else { return key }
        return DateFormatterCache.formatter(template: "MMMM yyyy").string(from: date)
    }

    static func previousMonth(from date: Date = Date()) -> String {
        guard let previous = Calendar.current.date(byAdding: .month, value: -1, to: date) else {
            return key(for: date)
        }
        return key(for: previous)
    }
}

enum DateDisplay {
    static func dayHeader(_ date: Date) -> String {
        let formatter = DateFormatterCache.formatter(
            template: "EEE, MMM d",
            timeZone: TimeZone(secondsFromGMT: 0) ?? .current
        )
        return formatter.string(from: date)
    }
}

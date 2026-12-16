import Foundation

/// Converts between a moment and the API's calendar-day strings (`yyyy-MM-dd`),
/// using the given calendar's time zone, so "today" is the phone's today.
public enum DayFormat {
    public static func string(from date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// The start of that day in `calendar`, or nil if `string` isn't `yyyy-MM-dd`.
    public static func date(from string: String, calendar: Calendar) -> Date? {
        let parts = string.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}

import Foundation

/// A habit as the API returns it, with streaks worked out for the "today" the app sent.
public struct Habit: Codable, Identifiable, Hashable, Sendable {
    /// UUIDv7 made by the server; sent as a string in JSON.
    public let id: UUID
    public let name: String
    public let emoji: String
    public let createdAt: Date
    public let doneToday: Bool
    public let currentStreak: Int
    public let bestStreak: Int
    /// The 7 days ending today, oldest first.
    public let lastSevenDays: [DayStatus]

    public init(
        id: UUID, name: String, emoji: String, createdAt: Date, doneToday: Bool,
        currentStreak: Int, bestStreak: Int, lastSevenDays: [DayStatus]
    ) {
        self.id = id
        self.name = name
        self.emoji = emoji
        self.createdAt = createdAt
        self.doneToday = doneToday
        self.currentStreak = currentStreak
        self.bestStreak = bestStreak
        self.lastSevenDays = lastSevenDays
    }
}

/// One day of the last-7-days row. `date` is a calendar day, `yyyy-MM-dd`.
public struct DayStatus: Codable, Hashable, Sendable {
    public let date: String
    public let done: Bool

    public init(date: String, done: Bool) {
        self.date = date
        self.done = done
    }
}

import Foundation
import Observation

/// What `HabitStore` needs from the API, so tests can swap in a fake.
public protocol HabitAPIProtocol: Sendable {
    func list(today: Date) async throws -> [Habit]
    func create(name: String, emoji: String, today: Date) async throws -> Habit
    func delete(id: Habit.ID) async throws
    func markDone(id: Habit.ID, today: Date) async throws -> Habit
    func unmark(id: Habit.ID, today: Date) async throws -> Habit
}

extension HabitAPI: HabitAPIProtocol {}

/// The state behind the habit list screen.
@MainActor
@Observable
public final class HabitStore {
    public enum LoadState: Equatable, Sendable {
        case idle
        case loading
        case loaded
        case failed(String)
    }

    public private(set) var state: LoadState = .idle
    public private(set) var habits: [Habit] = []
    /// A failed action (toggle, delete) to show briefly; the list itself is still usable.
    public var lastError: String?

    public var doneTodayCount: Int { habits.filter(\.doneToday).count }

    private let api: any HabitAPIProtocol
    /// Habits with a toggle request on its way; a second tap meanwhile is ignored.
    private var pending: Set<Habit.ID> = []
    private let now: @Sendable () -> Date

    /// `now` is read on every call, so "today" is right even after midnight.
    public init(api: any HabitAPIProtocol = HabitAPI(), now: @escaping @Sendable () -> Date = { Date() }) {
        self.api = api
        self.now = now
    }

    public func load() async {
        state = .loading
        do {
            habits = try await api.list(today: now())
            state = .loaded
        } catch {
            habits = []
            state = .failed(Self.message(for: error))
        }
    }

    public func retry() async {
        await load()
    }

    /// Marks today done, or undoes it, and shows the server's updated habit.
    public func toggle(_ habit: Habit) async {
        guard pending.insert(habit.id).inserted else { return }
        defer { pending.remove(habit.id) }
        do {
            let updated = habit.doneToday
                ? try await api.unmark(id: habit.id, today: now())
                : try await api.markDone(id: habit.id, today: now())
            if let index = habits.firstIndex(where: { $0.id == updated.id }) {
                habits[index] = updated
            }
        } catch {
            lastError = Self.message(for: error)
        }
    }

    /// Throws `APIError` so the add sheet can show the server's message.
    public func add(name: String, emoji: String) async throws {
        let created = try await api.create(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines), emoji: emoji, today: now())
        habits.append(created)
    }

    /// Removes the row at once; puts it back if the server says no.
    public func delete(_ habit: Habit) async {
        guard let index = habits.firstIndex(where: { $0.id == habit.id }) else { return }
        habits.remove(at: index)
        do {
            try await api.delete(id: habit.id)
        } catch {
            habits.insert(habit, at: min(index, habits.count))
            lastError = Self.message(for: error)
        }
    }

    /// Mirrors the server's rule: 1–40 characters after trimming.
    public static func isValidName(_ name: String) -> Bool {
        (1...40).contains(name.trimmingCharacters(in: .whitespacesAndNewlines).count)
    }

    private static func message(for error: any Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }
}

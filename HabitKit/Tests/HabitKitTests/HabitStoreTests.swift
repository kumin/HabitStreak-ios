import Foundation
import Testing
@testable import HabitKit

/// In-memory stand-in for the server.
actor FakeHabitAPI: HabitAPIProtocol {
    var habits: [Habit]
    var failWith: APIError?
    private(set) var calls: [String] = []
    private(set) var todays: [String] = []

    init(habits: [Habit] = []) {
        self.habits = habits
    }

    func setFailure(_ error: APIError?) { failWith = error }

    /// When set, markDone waits this long before answering, like a slow network.
    var markDoneDelay: Duration?
    func setMarkDoneDelay(_ delay: Duration?) { markDoneDelay = delay }

    private func record(_ call: String, _ today: Date?) throws {
        calls.append(call)
        if let today { todays.append(DayFormat.string(from: today, calendar: testCalendar)) }
        if let failWith { throw failWith }
    }

    func list(today: Date) async throws -> [Habit] {
        try record("list", today)
        return habits
    }

    func create(name: String, emoji: String, today: Date) async throws -> Habit {
        try record("create \(name)", today)
        let habit = makeHabit(id: uid(habits.count + 100), name: name, emoji: emoji)
        habits.append(habit)
        return habit
    }

    func delete(id: Habit.ID) async throws {
        try record("delete \(id)", nil)
        habits.removeAll { $0.id == id }
    }

    func markDone(id: Habit.ID, today: Date) async throws -> Habit {
        try record("markDone \(id)", today)
        if let markDoneDelay { try await Task.sleep(for: markDoneDelay) }
        return makeHabit(id: id, name: "Read", doneToday: true, streak: 1)
    }

    func unmark(id: Habit.ID, today: Date) async throws -> Habit {
        try record("unmark \(id)", today)
        return makeHabit(id: id, name: "Read", doneToday: false, streak: 0)
    }
}

/// A readable fixed UUID for tests: uid(1) is 00000000-0000-7000-8000-000000000001.
func uid(_ n: Int) -> UUID {
    UUID(uuidString: String(format: "00000000-0000-7000-8000-%012d", n))!
}

func makeHabit(id: UUID, name: String, emoji: String = "📚", doneToday: Bool = false, streak: Int = 0) -> Habit {
    Habit(id: id, name: name, emoji: emoji, createdAt: Date(timeIntervalSince1970: 0), doneToday: doneToday,
          currentStreak: streak, bestStreak: streak, lastSevenDays: [])
}

/// A clock the test can move forward.
final class FakeClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date

    init(_ start: Date) { current = start }

    var now: Date { lock.withLock { current } }

    func advance(hours: Double) { lock.withLock { current = current.addingTimeInterval(hours * 3600) } }
}

@MainActor
@Suite struct HabitStoreTests {
    let clock = FakeClock(testToday)

    func makeStore(_ api: FakeHabitAPI) -> HabitStore {
        let clock = clock
        return HabitStore(api: api, now: { clock.now })
    }

    @Test func loadSuccess() async {
        let api = FakeHabitAPI(habits: [makeHabit(id: uid(1), name: "Read", doneToday: true), makeHabit(id: uid(2), name: "Run")])
        let store = makeStore(api)

        await store.load()

        #expect(store.state == .loaded)
        #expect(store.habits.map(\.name) == ["Read", "Run"])
        #expect(store.doneTodayCount == 1)
    }

    @Test func loadFailureThenRetryRecovers() async {
        let api = FakeHabitAPI(habits: [makeHabit(id: uid(1), name: "Read")])
        await api.setFailure(.unreachable)
        let store = makeStore(api)

        await store.load()
        #expect(store.state == .failed(APIError.unreachable.localizedDescription))
        #expect(store.habits.isEmpty)

        await api.setFailure(nil)
        await store.retry()
        #expect(store.state == .loaded)
        #expect(store.habits.count == 1)
    }

    @Test func toggleUndoneCallsMarkDoneAndReplacesRow() async {
        let api = FakeHabitAPI(habits: [makeHabit(id: uid(1), name: "Read"), makeHabit(id: uid(2), name: "Run")])
        let store = makeStore(api)
        await store.load()

        await store.toggle(store.habits[0])

        #expect(await api.calls.last == "markDone \(uid(1))")
        #expect(store.habits[0].doneToday)
        #expect(store.habits[0].currentStreak == 1)
        #expect(store.habits.map(\.id) == [uid(1), uid(2)])
    }

    @Test func toggleDoneCallsUnmark() async {
        let api = FakeHabitAPI(habits: [makeHabit(id: uid(1), name: "Read", doneToday: true, streak: 1)])
        let store = makeStore(api)
        await store.load()

        await store.toggle(store.habits[0])

        #expect(await api.calls.last == "unmark \(uid(1))")
        #expect(!store.habits[0].doneToday)
    }

    @Test func toggleFailureKeepsRowAndSetsError() async {
        let api = FakeHabitAPI(habits: [makeHabit(id: uid(1), name: "Read")])
        let store = makeStore(api)
        await store.load()
        await api.setFailure(.unreachable)

        await store.toggle(store.habits[0])

        #expect(!store.habits[0].doneToday)
        #expect(store.lastError == APIError.unreachable.localizedDescription)
    }

    @Test func addAppendsHabit() async throws {
        let api = FakeHabitAPI(habits: [makeHabit(id: uid(1), name: "Read")])
        let store = makeStore(api)
        await store.load()

        try await store.add(name: "  Run  ", emoji: "🏃")

        #expect(store.habits.map(\.name) == ["Read", "Run"])
        #expect(await api.calls.last == "create Run")
    }

    @Test func addRethrowsServerError() async {
        let api = FakeHabitAPI()
        let store = makeStore(api)
        await store.load()
        await api.setFailure(.server(status: 400, detail: "name: must not be blank"))

        await #expect(throws: APIError.server(status: 400, detail: "name: must not be blank")) {
            try await store.add(name: "Read", emoji: "📚")
        }
        #expect(store.habits.isEmpty)
    }

    @Test func deleteRemovesRow() async {
        let api = FakeHabitAPI(habits: [makeHabit(id: uid(1), name: "Read"), makeHabit(id: uid(2), name: "Run")])
        let store = makeStore(api)
        await store.load()

        await store.delete(store.habits[0])

        #expect(store.habits.map(\.id) == [uid(2)])
        #expect(await api.calls.last == "delete \(uid(1))")
    }

    @Test func deleteFailureRestoresRowAtSameIndex() async {
        let api = FakeHabitAPI(habits: [makeHabit(id: uid(1), name: "Read"), makeHabit(id: uid(2), name: "Run"),
                                         makeHabit(id: uid(3), name: "Water")])
        let store = makeStore(api)
        await store.load()
        await api.setFailure(.unreachable)

        await store.delete(store.habits[1])

        #expect(store.habits.map(\.id) == [uid(1), uid(2), uid(3)])
        #expect(store.lastError == APIError.unreachable.localizedDescription)
    }

    @Test func todayIsReadOnEveryCall() async {
        let api = FakeHabitAPI(habits: [makeHabit(id: uid(1), name: "Read")])
        let store = makeStore(api)

        await store.load()
        clock.advance(hours: 24)
        await store.load()
        await store.toggle(store.habits[0])

        #expect(await api.todays == ["2026-12-11", "2026-12-12", "2026-12-12"])
    }

    @Test func nameValidationMatchesServer() {
        #expect(HabitStore.isValidName("Read"))
        #expect(HabitStore.isValidName("  Read  "))
        #expect(!HabitStore.isValidName("   "))
        #expect(!HabitStore.isValidName(""))
        #expect(HabitStore.isValidName(String(repeating: "a", count: 40)))
        #expect(!HabitStore.isValidName(String(repeating: "a", count: 41)))
    }

    @Test func secondTapWhilePendingIsIgnored() async {
        let api = FakeHabitAPI(habits: [makeHabit(id: uid(1), name: "Read")])
        await api.setMarkDoneDelay(.milliseconds(200))
        let store = makeStore(api)
        await store.load()
        let habit = store.habits[0]

        async let first: Void = store.toggle(habit)
        async let second: Void = store.toggle(habit)
        _ = await (first, second)

        #expect(await api.calls.filter { $0.hasPrefix("markDone") }.count == 1)
        #expect(store.habits[0].doneToday)
    }

    @Test func canToggleAgainAfterRequestFinishes() async {
        let api = FakeHabitAPI(habits: [makeHabit(id: uid(1), name: "Read")])
        let store = makeStore(api)
        await store.load()

        await store.toggle(store.habits[0])
        await store.toggle(store.habits[0])

        #expect(await api.calls.suffix(2) == ["markDone \(uid(1))", "unmark \(uid(1))"])
    }
}

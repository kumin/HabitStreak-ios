import Foundation
import Testing
@testable import HabitKit

/// Records the requests it's given and answers with a canned response.
final class FakeTransport: HTTPTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [URLRequest] = []
    private let status: Int
    private let body: Data
    private let error: (any Error)?

    init(status: Int = 200, json: String = "[]", error: (any Error)? = nil) {
        self.status = status
        self.body = Data(json.utf8)
        self.error = error
    }

    var requests: [URLRequest] { lock.withLock { recorded } }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        lock.withLock { recorded.append(request) }
        if let error { throw error }
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        return (body, response)
    }
}

/// Gregorian calendar in Ho Chi Minh time (UTC+7), so date maths can't accidentally pass in UTC.
let testCalendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")!
    return calendar
}()

/// 2026-12-11 at 00:30 local time: still 2026-12-10 in UTC.
let testToday = testCalendar.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 0, minute: 30))!

let habitJSON = """
{"id":"019b2a7e-5c1d-7a3e-9f10-3b6c2d8e4a11","name":"Read","emoji":"📚","createdAt":"2026-12-11T09:00:00.123456Z",
 "doneToday":true,"currentStreak":3,"bestStreak":5,
 "lastSevenDays":[{"date":"2026-12-05","done":false},{"date":"2026-12-06","done":false},
  {"date":"2026-12-07","done":true},{"date":"2026-12-08","done":false},{"date":"2026-12-09","done":true},
  {"date":"2026-12-10","done":true},{"date":"2026-12-11","done":true}]}
"""

/// Built from upper case on purpose: paths must still use the lower-case form.
let sampleID = UUID(uuidString: "019B2A7E-5C1D-7A3E-9F10-3B6C2D8E4A11")!
let sampleIDPath = "019b2a7e-5c1d-7a3e-9f10-3b6c2d8e4a11"

func makeAPI(_ transport: FakeTransport) -> HabitAPI {
    HabitAPI(baseURL: URL(string: "http://localhost:8080")!, transport: transport, calendar: testCalendar)
}

@Suite struct HabitAPITests {

    @Test func decodesHabit() async throws {
        let api = makeAPI(FakeTransport(json: "[\(habitJSON)]"))

        let habits = try await api.list(today: testToday)

        let habit = try #require(habits.first)
        #expect(habit.id == sampleID)
        #expect(habit.name == "Read")
        #expect(habit.emoji == "📚")
        #expect(habit.doneToday)
        #expect(habit.currentStreak == 3)
        #expect(habit.bestStreak == 5)
        #expect(habit.lastSevenDays.count == 7)
        #expect(habit.lastSevenDays.last == DayStatus(date: "2026-12-11", done: true))
        #expect(habit.createdAt == ISO8601DateFormatter().date(from: "2026-12-11T09:00:00Z")!.addingTimeInterval(0.123456))
    }

    @Test func decodesTimestampWithoutFraction() async throws {
        let json = habitJSON.replacingOccurrences(of: "09:00:00.123456Z", with: "09:00:00Z")
        let habits = try await makeAPI(FakeTransport(json: "[\(json)]")).list(today: testToday)
        #expect(habits.first?.createdAt == ISO8601DateFormatter().date(from: "2026-12-11T09:00:00Z"))
    }

    @Test func listSendsToday() async throws {
        let transport = FakeTransport(json: "[]")

        _ = try await makeAPI(transport).list(today: testToday)

        let request = try #require(transport.requests.first)
        #expect(request.httpMethod == "GET")
        #expect(request.url?.absoluteString == "http://localhost:8080/api/habits?today=2026-12-11")
    }

    @Test func createPostsJSON() async throws {
        let transport = FakeTransport(status: 201, json: habitJSON)

        let created = try await makeAPI(transport).create(name: "Read", emoji: "📚", today: testToday)

        #expect(created.name == "Read")
        let request = try #require(transport.requests.first)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "http://localhost:8080/api/habits?today=2026-12-11")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        let body = try JSONSerialization.jsonObject(with: try #require(request.httpBody)) as? [String: String]
        #expect(body == ["name": "Read", "emoji": "📚"])
    }

    @Test func markDoneAndUndoUseRightVerbs() async throws {
        let transport = FakeTransport(json: habitJSON)
        let api = makeAPI(transport)

        _ = try await api.markDone(id: sampleID, today: testToday)
        _ = try await api.unmark(id: sampleID, today: testToday)

        let requests = transport.requests
        #expect(requests.map(\.httpMethod) == ["PUT", "DELETE"])
        #expect(requests.allSatisfy {
            $0.url?.absoluteString == "http://localhost:8080/api/habits/\(sampleIDPath)/completions/2026-12-11?today=2026-12-11"
        })
    }

    @Test func deleteSendsDelete() async throws {
        let transport = FakeTransport(status: 204, json: "")

        try await makeAPI(transport).delete(id: sampleID)

        let request = try #require(transport.requests.first)
        #expect(request.httpMethod == "DELETE")
        #expect(request.url?.absoluteString == "http://localhost:8080/api/habits/\(sampleIDPath)")
    }

    @Test func pathsUseLowercaseUUID() async throws {
        let transport = FakeTransport(json: habitJSON)
        let api = makeAPI(transport)

        _ = try await api.markDone(id: sampleID, today: testToday)
        _ = try await api.unmark(id: sampleID, today: testToday)
        try await api.delete(id: sampleID)

        let paths = transport.requests.compactMap { $0.url?.path() }
        #expect(paths.count == 3)
        #expect(paths.allSatisfy { $0.contains(sampleIDPath) && $0 == $0.lowercased() })
    }

    @Test func problemDetailBecomesAPIError() async throws {
        let transport = FakeTransport(status: 400, json: """
            {"status":400,"title":"Bad Request","detail":"name: must not be blank","errors":{"name":"must not be blank"}}
            """)

        await #expect(throws: APIError.server(status: 400, detail: "name: must not be blank")) {
            try await makeAPI(transport).create(name: " ", emoji: "📚", today: testToday)
        }
    }

    @Test func errorWithoutProblemJSONStillHasDetail() async throws {
        let transport = FakeTransport(status: 500, json: "oops")

        await #expect(throws: APIError.server(status: 500, detail: "internal server error")) {
            try await makeAPI(transport).list(today: testToday)
        }
    }

    @Test func networkFailureBecomesUnreachable() async throws {
        let transport = FakeTransport(error: URLError(.cannotConnectToHost))

        await #expect(throws: APIError.unreachable) {
            try await makeAPI(transport).list(today: testToday)
        }
    }

    @Test func dayFormatUsesCalendarTimeZone() {
        #expect(DayFormat.string(from: testToday, calendar: testCalendar) == "2026-12-11")
        let parsed = DayFormat.date(from: "2026-12-11", calendar: testCalendar)
        #expect(parsed.map { DayFormat.string(from: $0, calendar: testCalendar) } == "2026-12-11")
        #expect(DayFormat.date(from: "nonsense", calendar: testCalendar) == nil)
    }
}

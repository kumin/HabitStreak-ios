import Foundation

/// Sends a request and returns the raw response. `URLSessionTransport` in the app, a fake in tests.
public protocol HTTPTransport: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

public struct URLSessionTransport: HTTPTransport {
    let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try await session.data(for: request)
    }
}

/// Client for the HabitStreak REST API (`/api/habits`).
public struct HabitAPI: Sendable {
    public let baseURL: URL
    public let calendar: Calendar
    let transport: any HTTPTransport

    public init(
        baseURL: URL = URL(string: "http://localhost:8080")!,
        transport: any HTTPTransport = URLSessionTransport(),
        calendar: Calendar = .current
    ) {
        self.baseURL = baseURL
        self.transport = transport
        self.calendar = calendar
    }

    public func list(today: Date) async throws -> [Habit] {
        try decode([Habit].self, from: await send("GET", "api/habits", today: today))
    }

    public func create(name: String, emoji: String, today: Date) async throws -> Habit {
        let body = try JSONEncoder().encode(["name": name, "emoji": emoji])
        return try decode(Habit.self, from: await send("POST", "api/habits", today: today, body: body))
    }

    public func delete(id: Habit.ID) async throws {
        _ = try await send("DELETE", "api/habits/\(idPath(id))", today: nil)
    }

    /// Marks the habit done for `today`.
    public func markDone(id: Habit.ID, today: Date) async throws -> Habit {
        try decode(Habit.self, from: await send("PUT", completionPath(id, today), today: today))
    }

    /// Undoes `today` for the habit.
    public func unmark(id: Habit.ID, today: Date) async throws -> Habit {
        try decode(Habit.self, from: await send("DELETE", completionPath(id, today), today: today))
    }

    // MARK: - Plumbing

    /// The id as it goes in a URL: lower case, the form the server returns.
    private func idPath(_ id: Habit.ID) -> String {
        id.uuidString.lowercased()
    }

    private func completionPath(_ id: Habit.ID, _ day: Date) -> String {
        "api/habits/\(idPath(id))/completions/\(DayFormat.string(from: day, calendar: calendar))"
    }

    private func send(_ method: String, _ path: String, today: Date?, body: Data? = nil) async throws -> Data {
        guard var components = URLComponents(url: baseURL.appending(path: path), resolvingAgainstBaseURL: false)
        else { throw APIError.invalidResponse }
        if let today {
            components.queryItems = [URLQueryItem(name: "today", value: DayFormat.string(from: today, calendar: calendar))]
        }
        guard let url = components.url else { throw APIError.invalidResponse }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await transport.data(for: request)
        } catch is URLError {
            throw APIError.unreachable
        }

        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            let problem = try? JSONDecoder().decode(Problem.self, from: data)
            let detail = problem?.detail ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
            throw APIError.server(status: http.statusCode, detail: detail)
        }
        return data
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try Self.decoder.decode(type, from: data)
        } catch {
            throw APIError.invalidResponse
        }
    }

    /// The server writes instants as ISO 8601, with or without fractional seconds.
    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            if let date = try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) {
                return date
            }
            if let date = try? Date(text, strategy: Date.ISO8601FormatStyle()) {
                return date
            }
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "Not an ISO 8601 date: \(text)"))
        }
        return decoder
    }()
}

/// The parts of the server's problem JSON the app uses.
private struct Problem: Decodable {
    let detail: String?
}

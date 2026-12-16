import Foundation

public enum APIError: Error, Equatable, Sendable {
    /// The server couldn't be reached (not running, no network).
    case unreachable
    /// The server answered with an error; `detail` is its problem-JSON message.
    case server(status: Int, detail: String)
    /// The response wasn't what the API promises.
    case invalidResponse
}

extension APIError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .unreachable:
            "Can't reach the HabitStreak server. Is it running?"
        case .server(_, let detail):
            detail
        case .invalidResponse:
            "The server sent an unexpected response."
        }
    }
}

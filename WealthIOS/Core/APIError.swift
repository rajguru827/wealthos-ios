import Foundation

enum APIError: LocalizedError {
    case invalidURL
    case server(statusCode: Int, message: String)
    case decoding
    case network
    case unauthenticated
    case underlying(String)

    var isNetworkError: Bool {
        if case .network = self { return true }
        return false
    }

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "The server address is not valid."
        case .server(_, let message):
            return message
        case .decoding:
            return "The server sent an unexpected response."
        case .network:
            return "Couldn't reach the server. Check the API URL and your network connection."
        case .unauthenticated:
            return "Your session expired. Please sign in again."
        case .underlying(let message):
            return message
        }
    }
}

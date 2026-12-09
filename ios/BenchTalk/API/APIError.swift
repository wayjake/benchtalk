import Foundation

/// Why a call failed. Branch on `code`, never on the message; show `message`
/// as is, since the server writes it for people.
nonisolated enum APIFailure: Error, Equatable {
    /// The server answered with `{ error: { code, message } }`.
    case server(APIError)
    /// No answer: offline, timed out, or the server is down.
    case offline
    /// An answer the app couldn't read.
    case unreadable

    var message: String {
        switch self {
        case .server(let error): error.message
        case .offline: "Can't reach BenchTalk. Check your connection and try again."
        case .unreadable: "Something went wrong. Try again."
        }
    }

    var code: APIError.Code? {
        if case .server(let error) = self { error.code } else { nil }
    }
}

nonisolated struct APIError: Error, Equatable, Sendable {
    let status: Int
    let code: Code
    let message: String
    /// Sent with 426 upgrade_required.
    let storeURL: URL?

    enum Code: String, UnknownCaseDecodable {
        case clientRequired = "client_required"
        case badRequest = "bad_request"
        case codeInvalid = "code_invalid"
        /// The token is missing, expired or revoked: clear it, go to sign-in.
        case unauthorized
        /// Wrong email or password. Also a 401, but keep the token.
        case invalidCredentials = "invalid_credentials"
        /// Signed in, but not allowed here (only staff post, a block): show the message.
        case forbidden
        case notFound = "not_found"
        case methodNotAllowed = "method_not_allowed"
        /// Someone else got there first (the last job spot): show the message and reload.
        case conflict
        case upgradeRequired = "upgrade_required"
        case tooManyAttempts = "too_many_attempts"
        case serverError = "server_error"
        case unknown
    }

    /// Reads an error body. Anything else non-2xx still becomes an error, with
    /// a code from the status, so a proxy's HTML error page can't crash a call.
    static func from(status: Int, body: Data) -> APIError {
        struct Envelope: Decodable {
            struct Body: Decodable {
                let code: Code
                let message: String?
                let storeUrl: URL?
            }
            let error: Body
        }
        if let envelope = try? JSONDecoder.api.decode(Envelope.self, from: body) {
            return APIError(
                status: status,
                code: envelope.error.code,
                message: envelope.error.message ?? APIFailure.unreadable.message,
                storeURL: envelope.error.storeUrl
            )
        }
        let code: Code = switch status {
        case 401: .unauthorized
        case 404: .notFound
        case 426: .upgradeRequired
        case 500...: .serverError
        default: .unknown
        }
        return APIError(status: status, code: code, message: APIFailure.unreadable.message, storeURL: nil)
    }
}

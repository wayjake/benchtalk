import Foundation
import UIKit

/// Calls /api/v1. Every request names the app (`BenchTalk-Client`) and, when
/// signed in, carries the device's token. Contract: docs/api/v1/README.md.
///
/// The client doesn't decide what a failure means for the app (sign out,
/// update screen): it reports it, and AppModel decides, so a 401 or 426 from
/// any call lands in one place.
struct APIClient: Sendable {
    let client: ClientInfo
    let tokens: TokenStore
    var session: URLSession = .shared

    // MARK: Endpoints

    func config() async throws(APIFailure) -> AppConfig {
        try await send("config")
    }

    func signIn(email: String, password: String) async throws(APIFailure) -> AuthToken {
        try await send("auth/password", method: "POST", body: [
            "email": email, "password": password, "deviceName": Self.deviceName,
        ])
    }

    func sendEmailCode(to email: String) async throws(APIFailure) -> EmailCodeSent {
        try await send("auth/email-code", method: "POST", body: ["email": email])
    }

    func verifyEmailCode(email: String, code: String) async throws(APIFailure) -> AuthToken {
        try await send("auth/email-code/verify", method: "POST", body: [
            "email": email, "code": code, "deviceName": Self.deviceName,
        ])
    }

    /// Revokes this device's token only.
    func signOut() async throws(APIFailure) {
        let _: Empty = try await send("auth/logout", method: "POST", signedIn: true)
    }

    func me() async throws(APIFailure) -> Me {
        try await send("me", signedIn: true)
    }

    // MARK: Family schedule

    func familySchedule() async throws(APIFailure) -> FamilySchedule {
        try await send("family/schedule", signedIn: true)
    }

    func setRSVP(playerId: String, eventType: EventType, eventId: String, status: RSVPStatus) async throws(APIFailure) -> RSVPSaved {
        try await send("rsvps", method: "PUT", body: [
            "playerId": playerId, "eventType": eventType.rawValue, "eventId": eventId, "status": status.rawValue,
        ], signedIn: true)
    }

    /// "I'll do it": the server keeps the spot under the family's first kid on that team.
    func takeJobSpot(jobId: String) async throws(APIFailure) -> JobUpdated {
        try await send("jobs/\(jobId)/spots", method: "POST", body: [:], signedIn: true)
    }

    /// "Can't do it".
    func giveBackJobSpot(jobId: String, signupId: String) async throws(APIFailure) -> JobUpdated {
        try await send("jobs/\(jobId)/spots/\(signupId)", method: "DELETE", signedIn: true)
    }

    // MARK: Plumbing

    /// "iPhone": a name for the device in the server's session list. iOS only
    /// gives apps the model, not the name someone gave their phone.
    static var deviceName: String { UIDevice.current.model }

    private struct Empty: Decodable {}

    func request(_ path: String, method: String = "GET", body: [String: String]? = nil, signedIn: Bool = false) -> URLRequest {
        let url = client.apiBase.appending(path: "api/v1").appending(path: path)
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = method
        request.setValue(client.header, forHTTPHeaderField: "BenchTalk-Client")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if signedIn, let token = tokens.read() {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try? JSONEncoder().encode(body)
        }
        return request
    }

    private func send<T: Decodable>(
        _ path: String, method: String = "GET", body: [String: String]? = nil, signedIn: Bool = false
    ) async throws(APIFailure) -> T {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request(path, method: method, body: body, signedIn: signedIn))
        } catch {
            throw .offline
        }
        guard let http = response as? HTTPURLResponse else { throw .unreadable }
        guard (200..<300).contains(http.statusCode) else {
            throw .server(APIError.from(status: http.statusCode, body: data))
        }
        if http.statusCode == 204 || data.isEmpty, let empty = Empty() as? T { return empty }
        do {
            return try JSONDecoder.api.decode(T.self, from: data)
        } catch {
            throw .unreadable
        }
    }
}

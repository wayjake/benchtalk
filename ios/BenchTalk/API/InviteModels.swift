import Foundation

// A family's invite (auth.join-invite): GET /invites/:code and
// POST /invites/:code/accept. docs/api/v1/README.md, "Invites".

nonisolated struct InviteAnswer: Decodable, Sendable {
    let invite: FamilyInvite
}

nonisolated struct FamilyInvite: Decodable, Sendable, Equatable {
    nonisolated enum State: String, UnknownCaseDecodable {
        case pending, accepted, expired, revoked, unknown
    }

    nonisolated struct Team: Decodable, Sendable, Equatable {
        let name: String
        let kind: String?
    }

    let state: State
    let team: Team
    let coachName: String
    /// The kids it links, full names, in name order.
    let kids: [String]
    /// Where it was sent: the sign-in code goes there too.
    let email: String

    /// An adult team: the player joins as themselves, so only the invited email can accept it.
    var adult: Bool { team.kind == "adult" }

    /// "Isla", "Isla and Leo", "Ava, Leo and Mia", like the web's /join.
    var kidsFirstNames: String {
        let first = kids.compactMap { $0.split(separator: " ").first.map(String.init) }
        guard let last = first.last else { return "your player" }
        return first.count == 1 ? last : first.dropLast().joined(separator: ", ") + " and " + last
    }
}

nonisolated struct InviteAccepted: Decodable, Sendable {
    nonisolated struct Team: Decodable, Sendable { let name: String }
    let team: Team
    /// Kids newly linked to the account (0 when they already were).
    let linked: Int
}

/// A web link the app opens itself (Universal Links). The paths must match what
/// the server claims in app/utils/universal-links.ts.
nonisolated enum AppLink: Equatable, Sendable {
    /// /join/<code>: a family's invite.
    case invite(code: String)
    /// /app/sign-in/<token>: a sign-in link asked for in the app (POST /auth/link).
    case signIn(token: String)

    /// Reads a link to the BenchTalk site (or, in Debug, the server the app talks to).
    init?(url: URL, apiBase: URL) {
        let hosts: Set<String> = ["www.benchtalk.app", "benchtalk.app", apiBase.host() ?? ""]
        guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = url.host()?.lowercased(), hosts.contains(host) else { return nil }
        let segments = url.pathComponents.filter { $0 != "/" }
        if segments.count == 2, segments[0] == "join", Self.isCode(segments[1]) {
            self = .invite(code: segments[1])
        } else if segments.count == 3, segments[0] == "app", segments[1] == "sign-in", Self.isCode(segments[2]) {
            self = .signIn(token: segments[2])
        } else {
            return nil
        }
    }

    /// Invite codes and sign-in tokens are letters, digits, - and _ (base64url); anything else isn't one.
    private static func isCode(_ text: String) -> Bool {
        (4...64).contains(text.count) && text.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
    }
}

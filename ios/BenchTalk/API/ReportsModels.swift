import Foundation

// The staff Reports page (messages.reports, docs/api/v1/README.md):
// GET /teams/:teamId/reports and POST /teams/:teamId/reports/:reportId.
// The server sends the words and says what each report allows.

nonisolated struct TeamReports: Decodable, Sendable, Equatable {
    let open: [Report]
    let handled: [Handled]
    let words: Words

    struct Report: Decodable, Sendable, Equatable, Identifiable {
        let id: String
        let reasonLabel: String
        /// A child may be at risk
        let urgent: Bool
        /// "Message by Sami Haddad · reported by Dana Wells"
        let byline: String
        /// The reported text as it was, when there was some
        let excerpt: String?
        /// The reporter's own words
        let details: String?
        let createdAt: Date
        /// False: it's about someone on the staff, so BenchTalk reviews it (`reviewNote` says so)
        let canResolve: Bool
        let reviewNote: String?
        let canRemove: Bool
        let removeLabel: String
        let dismissLabel: String
    }

    struct Handled: Decodable, Sendable, Equatable, Identifiable {
        let id: String
        let line: String
        let status: String
        let statusLabel: String

        var removed: Bool { status == "removed" }
    }

    struct Words: Decodable, Sendable, Equatable {
        let intro: String
        let emptyTitle: String
        let empty: String
        let handled: String
        let removeConfirm: String
    }

    enum CodingKeys: String, CodingKey { case open, handled, words }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        open = try container.decodeIfPresent(Lossy<Report>.self, forKey: .open)?.items ?? []
        handled = try container.decodeIfPresent(Lossy<Handled>.self, forKey: .handled)?.items ?? []
        words = try container.decode(Words.self, forKey: .words)
    }
}

/// POST /teams/:teamId/reports/:reportId
nonisolated struct ResolveReportBody: Encodable, Sendable, Equatable {
    let action: String

    static let remove = Self(action: "remove")
    static let dismiss = Self(action: "dismiss")
}

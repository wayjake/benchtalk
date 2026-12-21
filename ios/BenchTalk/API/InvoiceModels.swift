import Foundation

// The Invoices screen (finances.invoices), GET /teams/:teamId/finances/invoices,
// with the web page's sentences (docs/api/v1/README.md, "Invoices").

nonisolated struct InvoicesPage: Decodable, Sendable, Equatable {
    let intro: String
    let nextNumber: Int
    let totalCents: Int
    /// What Send would send now, one per family or staff member
    let drafts: [InvoiceDraft]
    let emptyText: String
    let sendNote: String
    /// Newest first
    let sent: [IssuedInvoice]
    let invoiceEmail: EmailEditor
    let receiptEmail: EmailEditor
    let webPath: String
}

nonisolated struct DraftLine: Decodable, Sendable, Equatable {
    let label: String
    let cents: Int
    /// "$40.00 refundable*", or nil
    let refundable: String?
}

nonisolated struct InvoiceDraft: Decodable, Sendable, Equatable, Identifiable {
    let key: String
    let name: String
    let totalCents: Int
    let lines: [DraftLine]
    /// What the refundable star means, when a line has one
    let footnote: String?
    /// Where it goes: "To …", no email on file, or staff (no email)
    let to: String
    let noEmail: Bool
    /// False for staff, who only see it in the app
    let emailed: Bool

    var id: String { key }
}

nonisolated struct IssuedInvoice: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let number: Int
    let name: String
    let issuedOn: String
    let totalCents: Int
    /// "due", "paid", "$20.00 left" or "money back"
    let status: String
    /// "success", "warning" or "neutral"
    let tone: String
    let lines: [DraftLine]
    let footnote: String?
    let payUrl: String?
}

/// The invoice or receipt email as saved, with what Insert offers
nonisolated struct EmailEditor: Decodable, Sendable, Equatable {
    let subject: String
    let body: String
    let defaultSubject: String
    let defaultBody: String
    let subjectMax: Int
    let bodyMax: Int
    let placeholders: [EmailPlaceholder]
    let intro: String
    let insertHint: String
    /// Who the preview can be shown for; none means a sample
    let previewFor: [PreviewFamily]
}

nonisolated struct EmailPlaceholder: Decodable, Sendable, Equatable, Identifiable {
    let key: String
    let label: String
    let hint: String
    /// "{family}", what Insert puts in
    let token: String

    var id: String { key }
}

nonisolated struct PreviewFamily: Decodable, Sendable, Equatable, Identifiable {
    let key: String
    let name: String

    var id: String { key }
}

nonisolated struct InvoicesActed: Decodable, Sendable {
    let page: InvoicesPage
}

/// One email as it would go out
nonisolated struct EmailPreview: Decodable, Sendable, Equatable {
    /// Whose it is: a family, "A sample family", or "Maria's latest payment"
    let forWhom: String
    let to: String
    let subject: String
    let text: String

    enum CodingKeys: String, CodingKey {
        case forWhom = "for"
        case to, subject, text
    }
}

nonisolated struct EmailPreviewed: Decodable, Sendable {
    let preview: EmailPreview
}

/// Which of the two emails
nonisolated enum TeamEmail: String, Sendable, Hashable {
    case invoice, receipt

    var title: String { self == .invoice ? "Invoice email" : "Receipt email" }
}

/// One action on the Invoices screen, with the web form's field names
nonisolated struct InvoiceAction: Encodable, Sendable, Equatable {
    let action: String
    var family: [String]?
    var sendKey: String?
    var email: String?
    var subject: String?
    var body: String?

    /// The families picked, with the saved email; the same key never sends twice
    static func send(_ families: [String], key: String) -> Self { Self(action: "send", family: families, sendKey: key) }

    /// Both empty put the default back
    static func save(_ email: TeamEmail, subject: String, body: String) -> Self {
        Self(action: email == .invoice ? "saveEmail" : "saveReceiptEmail", subject: subject, body: body)
    }

    static func preview(_ email: TeamEmail, subject: String, body: String, family: String?) -> Self {
        Self(action: "preview", family: family.map { [$0] }, email: email.rawValue, subject: subject, body: body)
    }

    enum CodingKeys: String, CodingKey { case action, family, sendKey, email, subject, body }

    func encode(to encoder: Encoder) throws {
        var box = encoder.container(keyedBy: CodingKeys.self)
        try box.encode(action, forKey: .action)
        // Send takes a list of families; preview names one
        if action == "preview" {
            try box.encodeIfPresent(family?.first, forKey: .family)
        } else {
            try box.encodeIfPresent(family, forKey: .family)
        }
        try box.encodeIfPresent(sendKey, forKey: .sendKey)
        try box.encodeIfPresent(email, forKey: .email)
        try box.encodeIfPresent(subject, forKey: .subject)
        try box.encodeIfPresent(body, forKey: .body)
    }
}

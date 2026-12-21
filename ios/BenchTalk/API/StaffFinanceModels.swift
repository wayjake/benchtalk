import Foundation

// The coach Finances tab (finances.overview, finances.record-payment,
// docs/api/v1/README.md → Finances for staff): GET /teams/:teamId/finances and
// one person's page, .../finances/:memberType/:memberId, with the actions on
// each. Amounts are whole cents; the server sends the sentences. A family's
// own Finances is FinanceModels.swift.

nonisolated struct TeamFinances: Decodable, Sendable, Equatable {
    let today: String
    let words: FinanceWords
    /// Team balance, owed to the team, owed to staff, due back to families
    let summary: [FinanceFigure]
    /// Venmo and Zelle payments that arrived by email, waiting for Record it
    let received: [ReceivedPayment]
    /// Families' "I sent a payment", waiting for Confirm it arrived
    let claims: [PaymentClaim]
    /// Who a received payment can be recorded for
    let families: [FinanceFamily]
    /// Shares not invoiced yet; nil when there's nothing to send
    let toInvoice: ToInvoice?
    let expenses: [ExpenseSummary]
    let people: [FinancePerson]
    let activity: [FinanceActivity]
    let payAccounts: [PayAccountRow]
    let methods: [PaymentMethodOption]
    let webPath: String

    var toConfirm: Int { received.count + claims.count }
}

nonisolated struct FinanceWords: Decodable, Sendable, Equatable {
    let family: String
    let families: String
    let capitalFamilies: String
    let adult: Bool

    enum CodingKeys: String, CodingKey {
        case family, families, adult
        case capitalFamilies = "Families"
    }
}

nonisolated struct FinanceFigure: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let label: String
    let cents: Int
    let hint: String
}

nonisolated struct ReceivedPayment: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let provider: String
    let providerLabel: String
    let payerName: String
    let amountCents: Int
    let note: String?
    let paidOn: String?
    /// Not proven to be from Venmo or the bank; already recorded by hand
    let warnings: [String]
    /// The family it was matched to, picked to start with
    let familyKey: String?
    let matchHint: String?
    let unmatchedHint: String
    let alsoConfirms: String?
}

nonisolated struct PaymentClaim: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let from: String
    let forNames: [String]
    let amountCents: Int
    let method: String
    let methodLabel: String
    let note: String?
    let createdAt: String
    /// Why no receipt can go out, or nil when it can
    let receiptNote: String?
}

nonisolated struct FinanceFamily: Decodable, Sendable, Equatable, Identifiable, Hashable {
    let key: String
    let name: String
    let staff: Bool
    let receiptNote: String?
    var id: String { key }
}

nonisolated struct ToInvoice: Decodable, Sendable, Equatable {
    let families: Int
    let totalCents: Int
}

nonisolated struct ExpenseSummary: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let name: String
    let category: String
    let dueDate: String?
    let refundable: Bool
    let settled: Bool
    let totalCents: Int
    let collectedCents: Int
    let stillOwedCents: Int
    let paidOutCents: Int
    let notInvoicedCents: Int

    var progress: Double { totalCents > 0 ? min(1, Double(collectedCents) / Double(totalCents)) : 0 }
}

nonisolated struct FinancePerson: Decodable, Sendable, Equatable, Identifiable, Hashable {
    /// player or staff
    let type: String
    let id: String
    let name: String
    let detail: String?
    /// Owes (> 0) or is owed (< 0), counting shares not invoiced yet
    let balanceCents: Int
    let notInvoiced: Bool
}

nonisolated struct FinanceActivity: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let text: String
    let memo: String?
    let occurredOn: String
    let by: String?
    let amountCents: Int
    let reversed: Bool
    let canUndo: Bool
    /// A family payment's receipt: when it last went out; nil when there's none to send
    let receipt: ReceiptSent?
}

nonisolated struct ReceiptSent: Decodable, Sendable, Equatable {
    let lastAt: String?
    /// How many times it went out
    let times: Int

    enum CodingKeys: String, CodingKey {
        case lastAt
        case times = "count"
    }
}

nonisolated struct PayAccountRow: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let provider: String
    let providerLabel: String
    let label: String
    let name: String?
    let status: String
}

/// What an action did: a sentence to show (a receipt sent, or why not), and the tab as it is now
nonisolated struct FinancesActed: Decodable, Sendable, Equatable {
    let message: String?
    let warn: Bool
    let finances: TeamFinances
}

// MARK: One person

nonisolated struct MemberFinances: Decodable, Sendable, Equatable {
    let today: String
    let type: String
    let id: String
    let name: String
    let detail: String?
    let about: String?
    let balanceCents: Int
    let owedCents: Int
    let dueBackCents: Int
    let shares: [MemberShare]
    let credit: String?
    let history: [MemberHistoryRow]
    let payment: PaymentForm
    let payBack: PayBackForm?
    let invoices: MemberInvoices?
    let codes: [NoteCode]
    let methods: [PaymentMethodOption]
    let webPath: String

    var isStaff: Bool { type == "staff" }
}

nonisolated struct MemberShare: Decodable, Sendable, Equatable, Identifiable {
    let expenseId: String
    let name: String
    let invoicedCents: Int
    let coveredOrBackCents: Int
    let paidCents: Int
    let leftCents: Int
    var id: String { expenseId }
}

nonisolated struct MemberHistoryRow: Decodable, Sendable, Equatable {
    let txnId: String
    let text: String
    let memo: String?
    let occurredOn: String
    let amountCents: Int
    let reversed: Bool
    let canUndo: Bool
    let receipt: ReceiptSent?
}

nonisolated struct PaymentForm: Decodable, Sendable, Equatable {
    let title: String
    let suggestedCents: Int?
    let siblings: [PaymentSibling]
    /// Nil for staff: their money gets no receipt
    let receipt: ReceiptChoice?
}

nonisolated struct PaymentSibling: Decodable, Sendable, Equatable, Identifiable {
    let key: String
    let name: String
    let owedCents: Int
    let ticked: Bool
    var id: String { key }
}

nonisolated struct ReceiptChoice: Decodable, Sendable, Equatable {
    let possible: Bool
    let note: String?
}

nonisolated struct PayBackForm: Decodable, Sendable, Equatable {
    let title: String
    let hint: String
    let suggestedCents: Int
    let memoLabel: String
}

nonisolated struct MemberInvoices: Decodable, Sendable, Equatable {
    /// The family's name when it's more than one player
    let familyName: String?
    let notInvoiced: NotInvoiced?
    let sent: [SentInvoice]
}

nonisolated struct NotInvoiced: Decodable, Sendable, Equatable {
    let totalCents: Int
    let lines: [NotInvoicedLine]
}

nonisolated struct NotInvoicedLine: Decodable, Sendable, Equatable {
    let label: String
    let who: String?
    let cents: Int
}

nonisolated struct SentInvoice: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let number: Int
    let issuedOn: String
    let totalCents: Int
    let status: String
    /// The family's no-sign-in page, to copy and send them
    let payUrl: String?
}

nonisolated struct NoteCode: Decodable, Sendable, Equatable {
    let name: String
    let code: String
}

nonisolated struct MemberActed: Decodable, Sendable, Equatable {
    let message: String?
    let warn: Bool
    let page: MemberFinances
}

// MARK: Actions

/// One action on the tab or a person's page, with the web form's field names.
/// Amounts are dollars as typed ("85.50"); a retry with the same clientKey posts once.
nonisolated struct FinanceAction: Encodable, Sendable, Equatable {
    let action: String
    var paymentId: String?
    var familyKey: String?
    var claimId: String?
    var txnId: String?
    var cents: String?
    var method: String?
    var occurredOn: String?
    var receipt: Bool?
    var sibling: [String]?
    var payerName: String?
    var memo: String?
    var clientKey: String?
    var invoiceId: String?

    static func recordReceived(_ paymentId: String, familyKey: String) -> Self {
        Self(action: "recordReceived", paymentId: paymentId, familyKey: familyKey)
    }

    static func dismissReceived(_ paymentId: String) -> Self { Self(action: "dismissReceived", paymentId: paymentId) }

    static func confirmClaim(_ claimId: String, amount: String, method: String, day: String, receipt: Bool, clientKey: String) -> Self {
        Self(action: "confirmClaim", claimId: claimId, cents: amount, method: method, occurredOn: day, receipt: receipt, clientKey: clientKey)
    }

    static func dismissClaim(_ claimId: String) -> Self { Self(action: "dismissClaim", claimId: claimId) }

    static func undo(_ txnId: String) -> Self { Self(action: "reverse", txnId: txnId, clientKey: "ios-undo-\(txnId)") }

    static func sendReceipt(_ txnId: String) -> Self { Self(action: "sendReceipt", txnId: txnId) }

    // swiftlint:disable:next function_parameter_count
    static func payment(amount: String, method: String, day: String, siblings: [String], payerName: String?, memo: String?, receipt: Bool, clientKey: String) -> Self {
        Self(
            action: "payment", cents: amount, method: method, occurredOn: day, receipt: receipt, sibling: siblings,
            payerName: payerName, memo: memo, clientKey: clientKey
        )
    }

    /// Just this family's invoice, with everything not invoiced yet
    static func sendFamily(clientKey: String) -> Self { Self(action: "sendFamily", clientKey: clientKey) }

    /// Emails a sent invoice to the family again
    static func resendInvoice(_ invoiceId: String) -> Self { Self(action: "resendInvoice", invoiceId: invoiceId) }

    static func payBack(amount: String, method: String, day: String, memo: String?, clientKey: String) -> Self {
        Self(action: "payBack", cents: amount, method: method, occurredOn: day, memo: memo, clientKey: clientKey)
    }
}

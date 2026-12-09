import Foundation

// The family's Finances (GET /api/v1/family/finances, docs/api/v1/README.md → Finances).
// Amounts are whole cents.

nonisolated struct FamilyFinances: Decodable, Sendable, Equatable {
    let multipleTeams: Bool
    let methods: [PaymentMethodOption]
    let teams: [TeamMoney]

    private enum CodingKeys: String, CodingKey { case multipleTeams, methods, teams }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        multipleTeams = try container.decodeIfPresent(Bool.self, forKey: .multipleTeams) ?? false
        methods = try container.decodeIfPresent(Lossy<PaymentMethodOption>.self, forKey: .methods)?.items ?? []
        teams = try container.decodeIfPresent(Lossy<TeamMoney>.self, forKey: .teams)?.items ?? []
    }
}

nonisolated struct PaymentMethodOption: Decodable, Sendable, Equatable, Identifiable, Hashable {
    let id: String
    let label: String
}

nonisolated struct TeamMoney: Decodable, Sendable, Equatable, Identifiable {
    let teamId: String
    let teamName: String
    let owedCents: Int
    let dueBackCents: Int
    let nothingYet: Bool
    let pay: PayInfo
    let pending: [PendingClaim]
    /// "I sent a payment" is offered (something is owed beyond what's pending)
    let claim: ClaimOffer?
    let invoices: [FamilyInvoice]
    let shares: [ShareRow]
    let history: [HistoryRow]

    var id: String { teamId }

    private enum CodingKeys: String, CodingKey {
        case teamId, teamName, owedCents, dueBackCents, nothingYet, pay, pending, claim, invoices, shares, history
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        teamId = try container.decode(String.self, forKey: .teamId)
        teamName = try container.decodeIfPresent(String.self, forKey: .teamName) ?? ""
        owedCents = try container.decodeIfPresent(Int.self, forKey: .owedCents) ?? 0
        dueBackCents = try container.decodeIfPresent(Int.self, forKey: .dueBackCents) ?? 0
        nothingYet = try container.decodeIfPresent(Bool.self, forKey: .nothingYet) ?? false
        pay = (try? container.decodeIfPresent(PayInfo.self, forKey: .pay)) ?? PayInfo(note: "", accounts: [])
        pending = try container.decodeIfPresent(Lossy<PendingClaim>.self, forKey: .pending)?.items ?? []
        claim = try? container.decodeIfPresent(ClaimOffer.self, forKey: .claim)
        invoices = try container.decodeIfPresent(Lossy<FamilyInvoice>.self, forKey: .invoices)?.items ?? []
        shares = try container.decodeIfPresent(Lossy<ShareRow>.self, forKey: .shares)?.items ?? []
        history = try container.decodeIfPresent(Lossy<HistoryRow>.self, forKey: .history)?.items ?? []
    }
}

nonisolated struct PayInfo: Decodable, Sendable, Equatable {
    /// Goes in the Venmo note or Zelle memo, so the coach can match the payment
    let note: String
    let accounts: [PayAccount]

    init(note: String, accounts: [PayAccount]) {
        self.note = note
        self.accounts = accounts
    }

    private enum CodingKeys: String, CodingKey { case note, accounts }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        note = try container.decodeIfPresent(String.self, forKey: .note) ?? ""
        accounts = try container.decodeIfPresent(Lossy<PayAccount>.self, forKey: .accounts)?.items ?? []
    }
}

nonisolated struct PayAccount: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    /// "venmo" or "zelle"
    let provider: String
    let handle: String
    let name: String?
    /// "@rockets-team", or the Zelle email or phone
    let label: String
    /// Venmo, while something is owed: opens Venmo with the amount and note
    let payURL: URL?

    private enum CodingKeys: String, CodingKey { case id, provider, handle, name, label, payUrl }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        provider = try container.decode(String.self, forKey: .provider)
        handle = try container.decode(String.self, forKey: .handle)
        name = try container.decodeIfPresent(String.self, forKey: .name)
        label = try container.decodeIfPresent(String.self, forKey: .label) ?? handle
        payURL = (try? container.decodeIfPresent(String.self, forKey: .payUrl))
            .flatMap { $0.flatMap(URL.init(string:)) }
            .flatMap { $0.scheme == "https" ? $0 : nil }
    }

    var isVenmo: Bool { provider == "venmo" }
    var isZelle: Bool { provider == "zelle" }
}

nonisolated struct PendingClaim: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let amountCents: Int
    let methodLabel: String
}

nonisolated struct ClaimOffer: Decodable, Sendable, Equatable {
    let suggestedCents: Int
    let method: String
}

nonisolated struct FamilyInvoice: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let number: Int
    let issuedOn: String
    let totalCents: Int
    let remainingCents: Int
    /// due, partPaid, paid or moneyBack
    let status: String
    /// "Due", "$70.00 left", "Paid", "Money back"
    let label: String
    let lines: [InvoiceLine]
    let footnote: String?

    var isOpen: Bool { remainingCents > 0 }

    private enum CodingKeys: String, CodingKey { case id, number, issuedOn, totalCents, remainingCents, status, label, lines, footnote }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        number = try container.decode(Int.self, forKey: .number)
        issuedOn = try container.decodeIfPresent(String.self, forKey: .issuedOn) ?? ""
        totalCents = try container.decode(Int.self, forKey: .totalCents)
        remainingCents = try container.decodeIfPresent(Int.self, forKey: .remainingCents) ?? 0
        status = try container.decodeIfPresent(String.self, forKey: .status) ?? "due"
        label = try container.decodeIfPresent(String.self, forKey: .label) ?? ""
        lines = try container.decodeIfPresent(Lossy<InvoiceLine>.self, forKey: .lines)?.items ?? []
        footnote = try container.decodeIfPresent(String.self, forKey: .footnote)
    }
}

nonisolated struct InvoiceLine: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let label: String
    let amountCents: Int
    let refundableText: String?
}

nonisolated struct ShareRow: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let itemName: String
    let details: String?
    let kidName: String?
    let chargedCents: Int
    let coveredCents: Int
    let refundedCents: Int
    /// owed, paid or covered
    let status: String
    /// "$42.00 left", "Paid", "Covered by the team"
    let label: String
    let dueDate: String?
    let refundableText: String?

    private enum CodingKeys: String, CodingKey {
        case id, itemName, details, kidName, chargedCents, coveredCents, refundedCents, status, label, dueDate, refundableText
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        itemName = try container.decodeIfPresent(String.self, forKey: .itemName) ?? "Team costs"
        details = try container.decodeIfPresent(String.self, forKey: .details)
        kidName = try container.decodeIfPresent(String.self, forKey: .kidName)
        chargedCents = try container.decode(Int.self, forKey: .chargedCents)
        coveredCents = try container.decodeIfPresent(Int.self, forKey: .coveredCents) ?? 0
        refundedCents = try container.decodeIfPresent(Int.self, forKey: .refundedCents) ?? 0
        status = try container.decodeIfPresent(String.self, forKey: .status) ?? "owed"
        label = try container.decodeIfPresent(String.self, forKey: .label) ?? ""
        dueDate = try container.decodeIfPresent(String.self, forKey: .dueDate)
        refundableText = try container.decodeIfPresent(String.self, forKey: .refundableText)
    }
}

nonisolated struct HistoryRow: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let text: String
    let memo: String?
    let kidName: String?
    let occurredOn: String
    /// Positive adds to what they owe; negative takes away (a payment, a refund)
    let amountCents: Int
}

nonisolated struct ClaimBody: Encodable, Sendable {
    let teamId: String
    let amount: String
    let method: String
    let note: String?
    let clientKey: String
}

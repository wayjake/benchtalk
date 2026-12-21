import Foundation

// Expenses for staff (finances.expenses, docs/api/v1/README.md → Expenses):
// GET /teams/:teamId/finances/expenses (what New expense offers), POST it to
// make one, and GET/POST .../expenses/:itemId for its page and actions. Amounts
// are whole cents; the server sends the sentences.

nonisolated struct ExpenseOption: Decodable, Sendable, Equatable, Identifiable, Hashable {
    let id: String
    let label: String
}

nonisolated struct ExpenseGame: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let opponent: String?
    let gameDate: String
    /// On the expense's page: whether it's one of the expense's games
    var linked: Bool?

    var label: String { "\(ShortDay.weekday(gameDate)) vs \(opponent ?? "TBD")" }
}

/// Someone who can share an expense, as the share editor starts them
nonisolated struct ShareMember: Decodable, Sendable, Equatable, Identifiable {
    /// "player:<id>" or "staff:<id>"
    let key: String
    let name: String
    let detail: String?
    let guest: Bool
    let ticked: Bool
    /// On an expense's page: a half share, and a fixed expense's own amount
    var half: Bool?
    var fixedCents: Int?

    var id: String { key }
}

nonisolated struct NewExpenseOptions: Decodable, Sendable, Equatable {
    let today: String
    let intro: String
    let detailsLabel: String
    let categories: [ExpenseOption]
    let defaultCategory: String
    let members: [ShareMember]
    let games: [ExpenseGame]
    let gamesHint: String
    let webPath: String
}

nonisolated struct ExpensePage: Decodable, Sendable, Equatable {
    let today: String
    let id: String
    let name: String
    let category: String
    let categoryLabel: String
    let details: String?
    let dueDate: String?
    let refundable: Bool
    let refundableCents: Int?
    /// "$1,100.00 split, rounded up", "Each person's own amount"
    let pricing: String?
    let settled: Bool
    let settledNote: SettledNote?
    let matchTotal: MatchTotal?
    let figures: [ExpenseFigure]
    let people: [ExpensePerson]
    let history: [ExpenseHistoryRow]
    let settle: SettlePreview?
    let shares: ExpenseShares?
    let payOut: PayOut
    let contribute: Contribute?
    let refundReceived: RefundReceived?
    let refundFamilies: RefundFamilies?
    let files: [ExpenseFile]
    let games: [ExpenseGame]
    let edit: ExpenseEdit
    let categories: [ExpenseOption]
    let methods: [PaymentMethodOption]
    let webPath: String

    nonisolated struct SettledNote: Decodable, Sendable, Equatable {
        let text: String
        let hint: String
        let canReopen: Bool
    }

    nonisolated struct MatchTotal: Decodable, Sendable, Equatable {
        let title: String
        let hint: String
        let button: String
    }

    nonisolated struct PayOut: Decodable, Sendable, Equatable {
        let hint: String
        let suggestedCents: Int?
        let paidFrom: [ExpenseOption]
    }

    nonisolated struct Contribute: Decodable, Sendable, Equatable {
        let hint: String
        let suggestedCents: Int?
        let from: [From]

        nonisolated struct From: Decodable, Sendable, Equatable, Identifiable {
            let id: String
            let label: String
            let newMoney: Bool
        }
    }

    nonisolated struct RefundReceived: Decodable, Sendable, Equatable {
        let hint: String
    }

    nonisolated struct RefundFamilies: Decodable, Sendable, Equatable {
        let title: String
        let memoLabel: String
        let options: [Refundee]

        nonisolated struct Refundee: Decodable, Sendable, Equatable, Identifiable {
            let key: String
            let name: String
            let invoicedCents: Int
            var id: String { key }
        }
    }
}

nonisolated struct ExpenseFigure: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let label: String
    let cents: Int
    let sub: String
}

nonisolated struct ExpensePerson: Decodable, Sendable, Equatable, Identifiable {
    let type: String
    let id: String
    let name: String
    let detail: String?
    let half: Bool
    /// Nil for an expense from before shares
    let shareCents: Int?
    let invoicedCents: Int
    /// Up (+) or down (-) on their next invoice
    let nextInvoiceCents: Int
    let coveredCents: Int
    let refundedCents: Int
    let paidCents: Int
    let leftCents: Int

    var person: FinancePerson { FinancePerson(type: type, id: id, name: name, detail: detail, balanceCents: 0, notInvoiced: false) }
}

nonisolated struct ExpenseHistoryRow: Decodable, Sendable, Equatable {
    let txnId: String
    let text: String
    let memo: String?
    let occurredOn: String
    // swiftlint:disable:next identifier_name
    let by: String?
    let amountCents: Int
    let reversed: Bool
    let canUndo: Bool
}

/// What settling would do; `ready` false carries why it can't yet
nonisolated struct SettlePreview: Decodable, Sendable, Equatable {
    let ready: Bool
    let message: String?
    let cost: String?
    let rows: [Row]?
    let outcome: String?
    /// A box to tick when less than the total was paid out
    let confirmPaidOut: String?

    nonisolated struct Row: Decodable, Sendable, Equatable, Identifiable {
        let key: String
        let name: String
        let finalCents: Int
        /// "$5.00 back", "$5.00 more", or nil when it doesn't change
        let change: String?
        let back: Bool
        var id: String { key }
    }
}

nonisolated struct ExpenseShares: Decodable, Sendable, Equatable {
    /// split or fixed
    let mode: String
    let totalCents: Int?
    /// cent or dollar
    let rounding: String
    /// A full share's price, fixed since the first invoice
    let unitCents: Int?
    let hint: String
    let note: String?
    let options: [ShareMember]
    /// Players whose family can't make any of the expense's games
    let cantGo: CantGo?

    nonisolated struct CantGo: Decodable, Sendable, Equatable {
        let games: Int
        let keys: [String]
    }
}

nonisolated struct ExpenseFile: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let name: String
    let url: String
    let isImage: Bool
}

nonisolated struct ExpenseEdit: Decodable, Sendable, Equatable {
    let detailsLabel: String
    let totalEditable: Bool
    let totalCents: Int?
    let roundUp: Bool
    let totalLocked: String?
}

nonisolated struct ExpenseCreated: Decodable, Sendable {
    let id: String
    let page: ExpensePage
}

nonisolated struct ExpenseActed: Decodable, Sendable {
    let page: ExpensePage
}

// MARK: Sending

/// A JSON body read like the web's form: some field names carry a person's
/// key ("weight:player:<id>"), so it's a dictionary rather than a struct.
nonisolated struct ExpenseBody: Encodable, Sendable, Equatable {
    nonisolated enum Value: Encodable, Sendable, Equatable {
        case text(String)
        case flag(Bool)
        case number(Int)
        case list([String])

        func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            switch self {
            case .text(let value): try container.encode(value)
            case .flag(let value): try container.encode(value)
            case .number(let value): try container.encode(value)
            case .list(let value): try container.encode(value)
            }
        }
    }

    private struct Key: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    var fields: [String: Value] = [:]

    init(_ fields: [String: Value] = [:]) { self.fields = fields }

    /// An action on an expense's page
    static func action(_ name: String, _ fields: [String: Value] = [:]) -> Self {
        var body = Self(fields)
        body.fields["action"] = .text(name)
        return body
    }

    subscript(name: String) -> Value? {
        get { fields[name] }
        set { fields[name] = newValue }
    }

    /// Sets a text field, or leaves it out when empty
    mutating func text(_ name: String, _ value: String?) {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        fields[name] = trimmed.isEmpty ? nil : .text(trimmed)
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: Key.self)
        for (name, value) in fields.sorted(by: { $0.key < $1.key }) {
            try container.encode(value, forKey: Key(stringValue: name))
        }
    }
}

// MARK: Share maths

/// A split expense's shares, worked out the way the server does
/// (shareTargets in app/utils/ledger.ts), so the editor shows each person's
/// share before saving. Full share = 2, half = 1.
nonisolated enum ShareMath {
    static let fullShare = 2

    /// To the nearest cent, or up to the next whole dollar
    static func round(_ numerator: Int, over denominator: Int, dollar: Bool) -> Int {
        if dollar {
            // Up to the next multiple of 100, in integers (the web's 1e-9 nudge isn't needed)
            let perDollar = denominator * 100
            return ((numerator + perDollar - 1) / perDollar) * 100
        }
        // Half up, as Math.round on positive amounts
        return (2 * numerator + denominator) / (2 * denominator)
    }

    /// Each picked person's share, in order; empty when there's no total or no one
    static func split(totalCents: Int?, weights: [Int], dollar: Bool, unitCents: Int?) -> [Int] {
        let weightSum = weights.reduce(0, +)
        guard weightSum > 0 else { return [] }
        let unit: Int
        if let unitCents {
            unit = unitCents
        } else {
            guard let totalCents, totalCents > 0 else { return [] }
            unit = round(totalCents * fullShare, over: weightSum, dollar: dollar)
        }
        return weights.map { round(unit * $0, over: fullShare, dollar: dollar) }
    }
}

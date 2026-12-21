import SwiftUI

/// The coach Finances tab, as the web's (finances.overview,
/// finances.record-payment): the four totals, Payments to confirm (Record it,
/// Confirm it arrived, Dismiss), Ready to invoice, the expenses, People (each
/// opens their page here), Recent activity with Undo and Send receipt, and How
/// families pay. Expenses (finances.expenses) and Invoices (finances.invoices)
/// open here; payment accounts open on the web until they're in the app.
struct CoachFinancesView: View {
    let me: Me
    let team: StaffTeam
    let switchTeam: (() -> Void)?
    @Environment(AppModel.self) private var app
    @State private var finances: TeamFinances?
    @State private var loadError: String?
    @State private var actionError: String?
    /// What the last action did (a receipt went out, or why not)
    @State private var banner: (text: String, warn: Bool)?
    /// The id of the row whose action is on its way
    @State private var busy: String?
    @State private var confirming: PaymentClaim?
    @State private var undoing: FinanceActivity?
    @State private var dismissingPayment: ReceivedPayment?
    @State private var dismissingClaim: PaymentClaim?
    @State private var path = NavigationPath()
    @State private var addingExpense = false

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if let finances {
                    content(finances)
                } else if let loadError {
                    CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load Finances", message: loadError) {
                        Button("Try again") { Task { await load() } }.buttonStyle(.btPrimary)
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(ScreenGround())
            .toolbar { CoachToolbar(me: me, team: team, switchTeam: switchTeam) }
            .navigationDestination(for: FinancePerson.self) { person in
                FinancesMemberView(team: team, type: person.type, id: person.id, name: person.name) { Task { await load() } }
            }
            .navigationDestination(for: ExpenseRoute.self) { route in
                ExpenseView(team: team, route: route) { Task { await load() } }
            }
            .navigationDestination(for: InvoicesRoute.self) { _ in
                InvoicesView(team: team) { Task { await load() } }
            }
        }
        .task { await load() }
        .sheet(isPresented: $addingExpense) {
            NewExpenseView(team: team) { made in
                Task { await load() }
                path.append(ExpenseRoute(id: made.id, name: made.page.name))
            }
        }
        .sheet(item: $confirming) { claim in
            if let finances {
                ConfirmClaimSheet(claim: claim, methods: finances.methods, today: finances.today) { action in
                    await act(action, row: claim.id)
                }
            }
        }
        .confirmationDialog("Undo this?", isPresented: Binding(get: { undoing != nil }, set: { if !$0 { undoing = nil } }), titleVisibility: .visible, presenting: undoing) { row in
            Button("Undo it", role: .destructive) { Task { await act(.undo(row.id), row: row.id) } }
                .accessibilityIdentifier("confirmUndo")
            Button("Keep it", role: .cancel) {}
        } message: { row in
            Text("\(row.text), \(Money.signed(row.amountCents)). It stays in the history, crossed out, with an entry that undoes it.")
        }
        .confirmationDialog("Not a team payment?", isPresented: Binding(get: { dismissingPayment != nil }, set: { if !$0 { dismissingPayment = nil } }), titleVisibility: .visible, presenting: dismissingPayment) { payment in
            Button("Dismiss it", role: .destructive) { Task { await act(.dismissReceived(payment.id), row: payment.id) } }
                .accessibilityIdentifier("confirmDismissPayment")
            Button("Keep it", role: .cancel) {}
        } message: { payment in
            Text("\(payment.payerName)'s \(Money.format(payment.amountCents)) won't be recorded for anyone.")
        }
        .confirmationDialog("It never arrived?", isPresented: Binding(get: { dismissingClaim != nil }, set: { if !$0 { dismissingClaim = nil } }), titleVisibility: .visible, presenting: dismissingClaim) { claim in
            Button("Dismiss it", role: .destructive) { Task { await act(.dismissClaim(claim.id), row: claim.id) } }
                .accessibilityIdentifier("confirmDismissClaim")
            Button("Keep it", role: .cancel) {}
        } message: { claim in
            Text("\(claim.from)'s \(Money.format(claim.amountCents)) comes off Payments to confirm. Nothing is recorded.")
        }
    }

    private func content(_ finances: TeamFinances) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Finances")
                        .font(.btDisplay)
                        .foregroundStyle(Palette.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text("What \(finances.words.families) and staff owe, what's been collected, and what's been paid out.")
                        .font(.btSmall)
                        .foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 4)
                .padding(.top, 8)

                if let actionError { ErrorBanner(message: actionError) }
                if let banner { BannerText(text: banner.text, warn: banner.warn) }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(finances.summary) { figure in FigureCard(figure: figure) }
                }

                if finances.toConfirm > 0 { toConfirm(finances) }
                if let toInvoice = finances.toInvoice {
                    readyToInvoice(toInvoice, finances: finances)
                } else if app.isOn(.financesInvoices) {
                    invoicesLink
                }
                expenses(finances)
                people(finances)
                activity(finances)
                payAccounts(finances)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .refreshable { await load() }
    }

    // MARK: Payments to confirm

    private func toConfirm(_ finances: TeamFinances) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: "Payments to confirm", count: finances.toConfirm)
            ForEach(finances.received) { payment in
                ReceivedPaymentCard(payment: payment, families: finances.families, busy: busy == payment.id) { familyKey in
                    Task { await act(.recordReceived(payment.id, familyKey: familyKey), row: payment.id) }
                } dismiss: {
                    dismissingPayment = payment
                }
            }
            ForEach(finances.claims) { claim in claimCard(claim) }
        }
    }

    private func claimCard(_ claim: PaymentClaim) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                (Text(claim.from).font(.btBodyStrong) + Text(" says they sent ") + Text(Money.format(claim.amountCents)).font(.btBodyStrong)
                    + Text(" on \(claim.methodLabel) for \(claim.forNames.joined(separator: " and ")).")) // swiftlint:disable:this line_length
                    .font(.btBody)
                    .foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let note = claim.note {
                    Text("“\(note)”").font(.btSmall).foregroundStyle(Palette.muted)
                }
                Button { confirming = claim } label: { BusyLabel(title: "Confirm it arrived", busy: busy == claim.id) }
                    .buttonStyle(.btPrimary)
                    .disabled(busy != nil)
                    .accessibilityIdentifier("confirmClaim-\(claim.from)")
                Button("It never arrived: dismiss") { dismissingClaim = claim }
                    .buttonStyle(.btQuiet)
                    .disabled(busy != nil)
                    .accessibilityIdentifier("dismissClaim-\(claim.from)")
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func readyToInvoice(_ toInvoice: ToInvoice, finances: TeamFinances) -> some View {
        let inApp = app.isOn(.financesInvoices)
        let row = HStack(spacing: 14) {
            Image(systemName: "doc.text.fill")
                .font(.title3)
                .foregroundStyle(Palette.primary)
                .frame(width: 40, height: 40)
                .background(Palette.surface, in: .rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 2) {
                Text("Ready to invoice").font(.btBodyStrong).foregroundStyle(Palette.ink)
                Text("\(toInvoice.families) \(toInvoice.families == 1 ? finances.words.family : finances.words.families) · \(Money.format(toInvoice.totalCents)) not invoiced yet. \(finances.words.capitalFamilies) only see it once you send.\(inApp ? "" : " Opens on the web.")")
                    .font(.btSmall)
                    .foregroundStyle(Palette.muted)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Image(systemName: inApp ? "chevron.right" : "arrow.up.right").font(.footnote).foregroundStyle(Palette.subtle)
        }
        .padding(16)
        .background(Palette.primarySoft, in: .rect(cornerRadius: 18))
        if inApp {
            NavigationLink(value: InvoicesRoute()) { row }
                .buttonStyle(.plain)
                .accessibilityIdentifier("readyToInvoice")
        } else {
            WebRowLink(path: "\(finances.webPath)/invoices") { row }
                .accessibilityIdentifier("readyToInvoice")
        }
    }

    /// Nothing to send: the sent invoices and the emails are still a tap away
    private var invoicesLink: some View {
        NavigationLink(value: InvoicesRoute()) {
            HStack(spacing: 14) {
                Image(systemName: "doc.text")
                    .font(.title3)
                    .foregroundStyle(Palette.primary)
                    .frame(width: 40, height: 40)
                    .background(Palette.surface, in: .rect(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Invoices").font(.btBodyStrong).foregroundStyle(Palette.ink)
                    Text("Nothing new to send. Every invoice sent, and the invoice and receipt emails.")
                        .font(.btSmall)
                        .foregroundStyle(Palette.muted)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Palette.subtle)
            }
            .padding(16)
            .background(Palette.surface, in: .rect(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("invoicesLink")
    }

    // MARK: Expenses

    private func expenses(_ finances: TeamFinances) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionHeading(title: "Expenses", count: finances.expenses.count)
                Spacer()
                if app.isOn(.financesExpenses) {
                    Button { addingExpense = true } label: {
                        Label("New expense", systemImage: "plus").font(.btLabel)
                    }
                    .buttonStyle(PillButtonStyle())
                    .accessibilityIdentifier("newExpense")
                } else {
                    WebRowLink(path: "\(finances.webPath)/items/new") {
                        Label("New expense", systemImage: "plus").font(.btLabel)
                    }
                    .buttonStyle(PillButtonStyle())
                    .accessibilityIdentifier("newExpense")
                }
            }
            if finances.expenses.isEmpty {
                Card {
                    Text("Add an expense like ref fees, a tournament or the hotel, and pick who shares it. Track what the team has paid and what each \(finances.words.family) still owes.")
                        .font(.btSmall)
                        .foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            ForEach(finances.expenses) { expense in
                if app.isOn(.financesExpenses) {
                    NavigationLink(value: ExpenseRoute(id: expense.id, name: expense.name)) { ExpenseCard(expense: expense) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("expense-\(expense.name)")
                } else {
                    WebRowLink(path: "\(finances.webPath)/items/\(expense.id)") { ExpenseCard(expense: expense) }
                        .accessibilityIdentifier("expense-\(expense.name)")
                }
            }
        }
    }

    // MARK: People

    private func people(_ finances: TeamFinances) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: "People", count: nil)
            Card {
                VStack(spacing: 0) {
                    ForEach(Array(finances.people.enumerated()), id: \.element.id) { index, person in
                        if index > 0 { Divider().padding(.leading, 16) }
                        NavigationLink(value: person) {
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(person.name).font(.btBody).foregroundStyle(Palette.ink)
                                    if let detail = person.detail {
                                        Text(detail).font(.btCaption).foregroundStyle(Palette.muted)
                                    }
                                }
                                Spacer(minLength: 8)
                                BalanceText(cents: person.balanceCents, note: person.notInvoiced ? "not invoiced" : nil)
                                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Palette.subtle)
                            }
                            .padding(.horizontal, 16)
                            .frame(minHeight: 52)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("person-\(person.name)")
                    }
                }
            }
        }
    }

    // MARK: Recent activity

    private func activity(_ finances: TeamFinances) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: "Recent activity", count: nil)
            if finances.activity.isEmpty {
                Text("Nothing yet.").font(.btSmall).foregroundStyle(Palette.muted).padding(.horizontal, 4)
            } else {
                Card {
                    VStack(spacing: 0) {
                        ForEach(Array(finances.activity.enumerated()), id: \.element.id) { index, row in
                            if index > 0 { Divider().padding(.leading, 16) }
                            LedgerRow(
                                text: row.text, memo: row.memo, detail: [ShortDay.text(row.occurredOn), row.by].compactMap { $0 }.joined(separator: " · "),
                                amount: Money.format(row.amountCents), reversed: row.reversed, receipt: row.receipt, canUndo: row.canUndo,
                                busy: busy == row.id
                            ) {
                                Task { await act(.sendReceipt(row.id), row: row.id) }
                            } undo: {
                                undoing = row
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: How families pay

    private func payAccounts(_ finances: TeamFinances) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: "How \(finances.words.families) pay", count: nil)
            Card {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(finances.payAccounts) { account in
                        WebRowLink(path: "\(finances.webPath)/accounts/\(account.id)") {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    (Text(account.providerLabel).font(.btBodyStrong) + Text(" \(account.label)")).font(.btBody).foregroundStyle(Palette.ink)
                                    Text(account.status).font(.btSmall).foregroundStyle(Palette.muted)
                                }
                                Spacer(minLength: 8)
                                Image(systemName: "arrow.up.right").font(.footnote).foregroundStyle(Palette.subtle)
                            }
                            .padding(16)
                            .contentShape(.rect)
                        }
                        Divider().padding(.leading, 16)
                    }
                    WebRowLink(path: finances.webPath) {
                        Label("Add Venmo or Zelle on the web", systemImage: "plus")
                            .font(.btLabel)
                            .foregroundStyle(Palette.primaryInk)
                            .padding(16)
                    }
                    if finances.payAccounts.isEmpty {
                        Text("With none, \(finances.words.families) are told to pay you the way you asked.")
                            .font(.btCaption).foregroundStyle(Palette.muted)
                            .padding([.horizontal, .bottom], 16)
                    }
                }
            }
        }
    }

    // MARK: Loading and acting

    private func load() async {
        do {
            finances = try await app.call { () async throws(APIFailure) in try await app.api.finances(team.id) }
            loadError = nil
        } catch {
            if finances == nil { loadError = error.message }
        }
    }

    /// The tab comes back with each action, so the lists are always what the server has.
    private func act(_ action: FinanceAction, row: String) async {
        busy = row
        defer { busy = nil }
        do {
            let done = try await app.call { () async throws(APIFailure) in try await app.api.financesAction(team.id, action) }
            finances = done.finances
            actionError = nil
            banner = done.message.map { ($0, done.warn) }
        } catch {
            actionError = error.message
            banner = nil
        }
    }
}

// MARK: Pieces shared with a person's page

/// "Payments to confirm" with its count, or a plain heading
struct SectionHeading: View {
    let title: String
    let count: Int?

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.btTitle).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
            if let count, count > 0 { Chip(text: "\(count)", tone: title == "Payments to confirm" ? .warning : .neutral) }
        }
        .padding(.horizontal, 4)
    }
}

/// What the last action did, in green, or amber when part of it didn't work (no receipt)
struct BannerText: View {
    let text: String
    let warn: Bool

    var body: some View {
        Text(text)
            .font(.btSmall)
            .foregroundStyle(warn ? Palette.ink : Palette.success)
            .fixedSize(horizontal: false, vertical: true)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(warn ? Palette.warningSoft : Palette.successSoft, in: .rect(cornerRadius: 14))
            .accessibilityIdentifier("financesBanner")
    }
}

/// Owes (> 0, in red), owed back (< 0, in green, as "owed $x"), or settled
struct BalanceText: View {
    let cents: Int
    var note: String?

    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            if cents > 0 {
                Text(Money.format(cents)).font(.btBodyStrong).foregroundStyle(Palette.danger)
            } else if cents < 0 {
                Text("owed \(Money.format(-cents))").font(.btBodyStrong).foregroundStyle(Palette.success)
            } else {
                Text("Settled").font(.btSmall).foregroundStyle(Palette.muted)
            }
            if let note { Text(note).font(.btCaption).foregroundStyle(Palette.muted) }
        }
    }
}

/// Opens a Finances page on the web (expenses, invoices, payment accounts) until it's in the app
struct WebRowLink<Label: View>: View {
    let path: String
    @ViewBuilder let label: () -> Label
    @Environment(AppModel.self) private var app

    var body: some View {
        if let url = app.webURL(path) {
            Link(destination: url) { label() }.buttonStyle(.plain)
        }
    }
}

private struct FigureCard: View {
    let figure: FinanceFigure

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 4) {
                Text(figure.label).font(.btCaption).foregroundStyle(Palette.muted)
                Text(Money.format(figure.cents))
                    .font(.btTitle)
                    .foregroundStyle(Palette.ink)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                Text(figure.hint).font(.btCaption).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 110, alignment: .topLeading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("figure-\(figure.id)")
    }
}

private struct ExpenseCard: View {
    let expense: ExpenseSummary

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(expense.name).font(.btBodyStrong).foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    Text(Money.format(expense.totalCents)).font(.btBodyStrong).foregroundStyle(Palette.ink)
                }
                HStack(spacing: 6) {
                    Chip(text: expense.category)
                    if expense.refundable { Chip(text: "Refundable", tone: .primary) }
                    if expense.settled { Chip(text: "Settled", tone: .success) }
                    if let due = expense.dueDate { Text("Due \(due)").font(.btCaption).foregroundStyle(Palette.muted) }
                }
                ProgressView(value: expense.progress).tint(Palette.success)
                HStack {
                    figure("Collected", expense.collectedCents)
                    figure("Still owed", expense.stillOwedCents)
                    figure("Paid out", expense.paidOutCents)
                }
                if expense.notInvoicedCents > 0 {
                    Text("\(Money.format(expense.notInvoicedCents)) not invoiced yet").font(.btCaption).foregroundStyle(Palette.warning)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func figure(_ label: String, _ cents: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).font(.btCaption).foregroundStyle(Palette.muted)
            Text(Money.format(cents)).font(.btLabel).foregroundStyle(Palette.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One line of history: what it was, when, the amount, and Send receipt and Undo where they apply
struct LedgerRow: View {
    let text: String
    let memo: String?
    let detail: String
    let amount: String
    let reversed: Bool
    let receipt: ReceiptSent?
    let canUndo: Bool
    let busy: Bool
    let sendReceipt: () -> Void
    let undo: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(text).font(.btBody).foregroundStyle(reversed ? Palette.muted : Palette.ink).strikethrough(reversed)
                    if let memo { Text(memo).font(.btSmall).foregroundStyle(Palette.muted) }
                    Text(detail).font(.btCaption).foregroundStyle(Palette.muted)
                }
                Spacer(minLength: 8)
                Text(amount).font(.btBodyStrong).foregroundStyle(reversed ? Palette.muted : Palette.ink).strikethrough(reversed)
            }
            if receipt != nil || canUndo {
                HStack(spacing: 16) {
                    if let receipt {
                        Button(receipt.times > 0 ? "Send receipt again" : "Send receipt", action: sendReceipt)
                            .font(.btLabel)
                            .accessibilityIdentifier("sendReceipt-\(text)")
                    }
                    if canUndo {
                        Button("Undo", action: undo).font(.btLabel).tint(Palette.danger)
                            .accessibilityIdentifier("undo-\(text)")
                    }
                    if busy { ProgressView() }
                }
                .disabled(busy)
                .frame(minHeight: 32)
            }
            if let receipt, receipt.times > 0 {
                Text(receipt.times == 1 ? "Receipt sent" : "Receipt sent \(receipt.times) times")
                    .font(.btCaption).foregroundStyle(Palette.success)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .accessibilityElement(children: .contain)
    }
}

import SwiftUI

/// One player's family or staff member on Finances, as the web's: their
/// balance, what each share comes to, Record a payment, Pay back, their
/// invoices with the pay link, history with Send receipt and Undo, and the
/// codes their Venmo notes carry.
struct FinancesMemberView: View {
    let team: StaffTeam
    let type: String
    let id: String
    let name: String
    /// The tab reloads when something changed here
    let changed: () -> Void
    @Environment(AppModel.self) private var app
    @State private var page: MemberFinances?
    @State private var loadError: String?
    @State private var actionError: String?
    @State private var banner: (text: String, warn: Bool)?
    @State private var busy: String?
    @State private var paying = false
    @State private var payingBack = false
    @State private var undoing: MemberHistoryRow?
    @State private var copied: String?
    @State private var sendingInvoice = false
    @State private var resending: SentInvoice?
    /// One per invoice to send, so a second tap sends nothing more
    @State private var sendKey = UUID().uuidString

    var body: some View {
        Group {
            if let page {
                content(page)
            } else if let loadError {
                CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load \(name)", message: loadError) {
                    Button("Try again") { Task { await load() } }.buttonStyle(.btPrimary)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(ScreenGround())
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
        .sheet(isPresented: $paying) {
            if let page {
                RecordPaymentSheet(page: page) { action in await act(action, row: "payment", closeSheet: true) }
            }
        }
        .sheet(isPresented: $payingBack) {
            if let page, let payBack = page.payBack {
                PayBackSheet(form: payBack, methods: page.methods, today: page.today) { action in await act(action, row: "payBack", closeSheet: true) }
            }
        }
        .confirmationDialog("Send their invoice?", isPresented: $sendingInvoice, titleVisibility: .visible) {
            Button("Send it") { Task { await sendInvoice() } }
                .accessibilityIdentifier("confirmSendFamily")
            Button("Not yet", role: .cancel) {}
        } message: {
            Text("Everything not invoiced yet goes on one invoice, emailed to them with a link to pay. Once sent, an invoice never changes.")
        }
        .confirmationDialog(
            "Email it again?", isPresented: Binding(get: { resending != nil }, set: { if !$0 { resending = nil } }), titleVisibility: .visible, presenting: resending
        ) { invoice in
            Button("Email it") { Task { await act(.resendInvoice(invoice.id), row: invoice.id, done: "Emailed invoice #\(invoice.number) again.") } }
                .accessibilityIdentifier("confirmResend")
            Button("Not now", role: .cancel) {}
        } message: { invoice in
            Text("Invoice #\(invoice.number) goes to them again, as it was sent.")
        }
        .confirmationDialog("Undo this?", isPresented: Binding(get: { undoing != nil }, set: { if !$0 { undoing = nil } }), titleVisibility: .visible, presenting: undoing) { row in
            Button("Undo it", role: .destructive) { Task { await act(.undo(row.txnId), row: row.txnId) } }
                .accessibilityIdentifier("confirmUndo")
            Button("Keep it", role: .cancel) {}
        } message: { row in
            Text("\(row.text), \(Money.signed(row.amountCents)). It stays in the history, crossed out, with an entry that undoes it.")
        }
    }

    private func content(_ page: MemberFinances) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header(page)
                if let actionError { ErrorBanner(message: actionError) }
                if let banner { BannerText(text: banner.text, warn: banner.warn) }
                Button { paying = true } label: { Label(page.payment.title, systemImage: "dollarsign.circle") }
                    .buttonStyle(.btPrimary)
                    .accessibilityIdentifier("recordPayment")
                if let payBack = page.payBack {
                    VStack(alignment: .leading, spacing: 6) {
                        Button { payingBack = true } label: { Label(payBack.title, systemImage: "arrow.uturn.left") }
                            .buttonStyle(.btRaised)
                            .accessibilityIdentifier("payBack")
                        Text(payBack.hint).font(.btCaption).foregroundStyle(Palette.muted).padding(.horizontal, 4)
                    }
                }
                if !page.shares.isEmpty { shares(page) }
                if let invoices = page.invoices { invoicesCard(invoices, page: page) }
                history(page)
                if !page.codes.isEmpty { codes(page) }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
    }

    private func header(_ page: MemberFinances) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(page.balanceCents > 0 ? "Owes" : page.balanceCents < 0 ? "Owed back" : "Balance")
                        .font(.btLabel).foregroundStyle(Palette.muted)
                    Spacer()
                    BalanceText(cents: page.balanceCents)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("memberBalance")
                if let detail = page.detail { Chip(text: detail) }
                if let about = page.about { Text(about).font(.btSmall).foregroundStyle(Palette.muted) }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func shares(_ page: MemberFinances) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: "What they owe for", count: nil)
            Card {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(page.shares.enumerated()), id: \.element.id) { index, share in
                        if index > 0 { Divider().padding(.leading, 16) }
                        if app.isOn(.financesExpenses) {
                            NavigationLink(value: ExpenseRoute(id: share.expenseId, name: share.name)) { shareRow(share) }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("share-\(share.name)")
                        } else {
                            shareRow(share)
                        }
                    }
                    if let credit = page.credit {
                        Divider()
                        Text(credit).font(.btSmall).foregroundStyle(Palette.success).padding(16)
                    }
                }
            }
        }
    }

    private func shareRow(_ share: MemberShare) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(share.name).font(.btBody).foregroundStyle(Palette.ink)
                Spacer(minLength: 8)
                if share.leftCents > 0 {
                    Text("\(Money.format(share.leftCents)) left").font(.btBodyStrong).foregroundStyle(Palette.danger)
                } else {
                    Text("Done").font(.btBodyStrong).foregroundStyle(Palette.success)
                }
            }
            Text(shareLine(share)).font(.btCaption).foregroundStyle(Palette.muted)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private func shareLine(_ share: MemberShare) -> String {
        var parts = ["Invoiced \(Money.format(share.invoicedCents))"]
        if share.coveredOrBackCents > 0 { parts.append("covered or back \(Money.format(share.coveredOrBackCents))") }
        if share.paidCents > 0 { parts.append("paid \(Money.format(share.paidCents))") }
        return parts.joined(separator: " · ")
    }

    private func invoicesCard(_ invoices: MemberInvoices, page: MemberFinances) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: "Invoices", count: nil)
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    if let family = invoices.familyName {
                        Text("For the whole \(page.isStaff ? "account" : "family"): \(family).").font(.btSmall).foregroundStyle(Palette.muted)
                    }
                    if let pending = invoices.notInvoiced {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Not invoiced yet: \(Money.format(pending.totalCents))").font(.btLabel).foregroundStyle(Palette.ink)
                            ForEach(Array(pending.lines.enumerated()), id: \.offset) { _, line in
                                HStack {
                                    Text(line.who.map { "\(line.label) · \($0)" } ?? line.label).font(.btSmall).foregroundStyle(Palette.muted)
                                    Spacer(minLength: 8)
                                    Text(Money.format(line.cents)).font(.btSmall).foregroundStyle(Palette.muted)
                                }
                            }
                            sendInvoiceButton(page).padding(.top, 4)
                        }
                        .padding(12)
                        .background(Palette.primarySoft, in: .rect(cornerRadius: 12))
                    } else {
                        Text("Nothing new to invoice.").font(.btSmall).foregroundStyle(Palette.muted)
                    }
                    ForEach(invoices.sent) { invoice in
                        Divider()
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Invoice #\(invoice.number)").font(.btBody).foregroundStyle(Palette.ink)
                                Text("\(ShortDay.text(invoice.issuedOn)) · \(invoice.status)").font(.btCaption).foregroundStyle(Palette.muted)
                            }
                            Spacer(minLength: 8)
                            Text(Money.format(invoice.totalCents)).font(.btBodyStrong).foregroundStyle(Palette.ink)
                        }
                        HStack(spacing: 20) {
                            if let url = invoice.payUrl {
                                Button(copied == invoice.id ? "Copied" : "Copy pay link") {
                                    UIPasteboard.general.string = url
                                    copied = invoice.id
                                }
                                .accessibilityIdentifier("copyPayLink-\(invoice.number)")
                            }
                            if app.isOn(.financesInvoices) {
                                Button { resending = invoice } label: { BusyLabel(title: "Email it again", busy: busy == invoice.id) }
                                    .disabled(busy != nil)
                                    .accessibilityIdentifier("resend-\(invoice.number)")
                            }
                        }
                        .font(.btLabel)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder
    private func sendInvoiceButton(_ page: MemberFinances) -> some View {
        if app.isOn(.financesInvoices) {
            Button { sendingInvoice = true } label: { BusyLabel(title: "Send their invoice", busy: busy == "sendFamily") }
                .buttonStyle(.btRaised)
                .disabled(busy != nil)
                .accessibilityIdentifier("sendFamily")
        } else {
            WebRowLink(path: page.webPath) {
                Label("Send their invoice on the web", systemImage: "arrow.up.right").font(.btLabel).foregroundStyle(Palette.primaryInk)
            }
        }
    }

    private func sendInvoice() async {
        await act(.sendFamily(clientKey: "ios-invoice-\(sendKey)"), row: "sendFamily", done: "Sent their invoice.")
        sendKey = UUID().uuidString
    }

    private func history(_ page: MemberFinances) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: "History", count: nil)
            if page.history.isEmpty {
                Text("Nothing yet.").font(.btSmall).foregroundStyle(Palette.muted).padding(.horizontal, 4)
            } else {
                Card {
                    VStack(spacing: 0) {
                        ForEach(Array(page.history.enumerated()), id: \.offset) { index, row in
                            if index > 0 { Divider().padding(.leading, 16) }
                            LedgerRow(
                                text: row.text, memo: row.memo, detail: ShortDay.text(row.occurredOn), amount: Money.signed(row.amountCents),
                                reversed: row.reversed, receipt: row.receipt, canUndo: row.canUndo, busy: busy == row.txnId
                            ) {
                                Task { await act(.sendReceipt(row.txnId), row: row.txnId) }
                            } undo: {
                                undoing = row
                            }
                        }
                    }
                }
            }
        }
    }

    private func codes(_ page: MemberFinances) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeading(title: "Venmo note codes", count: nil)
            Text("When this family pays from the app, their Venmo note carries their code, so you can tell whose payment it is.")
                .font(.btSmall).foregroundStyle(Palette.muted).padding(.horizontal, 4)
            ForEach(page.codes, id: \.code) { code in
                (Text("\(code.name): ") + Text(code.code).font(.system(.body, design: .monospaced).weight(.semibold)))
                    .font(.btSmall)
                    .foregroundStyle(Palette.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Palette.surface2, in: .rect(cornerRadius: 10))
            }
        }
    }

    private func load() async {
        do {
            page = try await app.call { () async throws(APIFailure) in try await app.api.memberFinances(team.id, type: type, id: id) }
            loadError = nil
        } catch {
            if page == nil { loadError = error.message }
        }
    }

    /// `done` is what to say when the server has nothing to add
    private func act(_ action: FinanceAction, row: String, closeSheet: Bool = false, done note: String = "Done.") async {
        busy = row
        defer { busy = nil }
        do {
            let done = try await app.call { () async throws(APIFailure) in try await app.api.memberFinancesAction(team.id, type: type, id: id, action) }
            page = done.page
            actionError = nil
            banner = (done.message ?? note, done.warn)
            if closeSheet {
                paying = false
                payingBack = false
            }
            changed()
        } catch {
            actionError = error.message
            banner = nil
            if closeSheet {
                paying = false
                payingBack = false
            }
        }
    }
}

// MARK: Record a payment

/// Venmo, cash or a check that reached the team: how much, how, when, which
/// brothers and sisters it's also for, who paid it, a note, and a receipt.
struct RecordPaymentSheet: View {
    let page: MemberFinances
    let record: (FinanceAction) async -> Void
    @State private var amount: String
    @State private var method = "venmo"
    @State private var day: Date
    @State private var siblings: Set<String>
    @State private var payerName = ""
    @State private var memo = ""
    @State private var receipt: Bool
    @State private var busy = false
    @State private var clientKey = "ios-\(UUID().uuidString)"

    init(page: MemberFinances, record: @escaping (FinanceAction) async -> Void) {
        self.page = page
        self.record = record
        _amount = State(initialValue: page.payment.suggestedCents.map(Money.plain) ?? "")
        _day = State(initialValue: APIDate.day(page.today) ?? .now)
        _siblings = State(initialValue: Set(page.payment.siblings.filter(\.ticked).map(\.key)))
        _receipt = State(initialValue: page.payment.receipt?.possible ?? false)
    }

    private func trimmed(_ text: String) -> String? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    var body: some View {
        MoneySheet(
            title: page.payment.title, intro: "Venmo, cash or a check that reached the team, for \(page.name).", button: "Record payment",
            cents: AmountField.cents(amount), error: nil, busy: busy, identifier: "recordPaymentButton"
        ) {
            busy = true
            Task {
                await record(.payment(
                    amount: AmountField.typed(amount), method: method, day: ShortDay.iso(day), siblings: page.payment.siblings.map(\.key).filter(siblings.contains),
                    payerName: trimmed(payerName), memo: trimmed(memo), receipt: receipt, clientKey: clientKey
                ))
                busy = false
            }
        } fields: {
            AmountField(label: "Amount", amount: $amount, identifier: "paymentAmount")
            MethodPicker(methods: page.methods, method: $method)
            DayField(label: "Paid on", day: $day)
            if !page.payment.siblings.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Also for").font(.btLabel).foregroundStyle(Palette.ink)
                    ForEach(page.payment.siblings) { sibling in
                        Toggle(isOn: Binding(
                            get: { siblings.contains(sibling.key) },
                            set: { on in if on { siblings.insert(sibling.key) } else { siblings.remove(sibling.key) } }
                        )) {
                            HStack {
                                Text(sibling.name).font(.btBody)
                                Spacer()
                                Text(sibling.owedCents > 0 ? Money.format(sibling.owedCents) : "Settled").font(.btSmall).foregroundStyle(Palette.muted)
                            }
                        }
                        .accessibilityIdentifier("sibling-\(sibling.name)")
                    }
                    Text("Brothers and sisters listed under the same email. It pays each one's balance in turn.")
                        .font(.btCaption).foregroundStyle(Palette.muted)
                }
            }
            NoteField(label: "Paid by someone else", placeholder: "Grandma, a sponsor…", text: $payerName, identifier: "payerName")
            NoteField(label: "Note for staff", placeholder: "", text: $memo, identifier: "paymentMemo")
            if let choice = page.payment.receipt { ReceiptToggle(on: $receipt, note: choice.note) }
        }
    }
}

// MARK: Pay back

struct PayBackSheet: View {
    let form: PayBackForm
    let methods: [PaymentMethodOption]
    let payBack: (FinanceAction) async -> Void
    @State private var amount: String
    @State private var method = "venmo"
    @State private var day: Date
    @State private var memo = ""
    @State private var busy = false
    @State private var clientKey = "ios-\(UUID().uuidString)"

    init(form: PayBackForm, methods: [PaymentMethodOption], today: String, payBack: @escaping (FinanceAction) async -> Void) {
        self.form = form
        self.methods = methods
        self.payBack = payBack
        _amount = State(initialValue: Money.plain(form.suggestedCents))
        _day = State(initialValue: APIDate.day(today) ?? .now)
    }

    var body: some View {
        MoneySheet(
            title: form.title, intro: form.hint, button: "Record it", cents: AmountField.cents(amount), error: nil, busy: busy, identifier: "payBackButton"
        ) {
            busy = true
            let note = memo.trimmingCharacters(in: .whitespacesAndNewlines)
            Task {
                await payBack(.payBack(amount: AmountField.typed(amount), method: method, day: ShortDay.iso(day), memo: note.isEmpty ? nil : note, clientKey: clientKey))
                busy = false
            }
        } fields: {
            AmountField(label: "Amount", amount: $amount, identifier: "payBackAmount")
            MethodPicker(methods: methods, method: $method)
            DayField(label: "Paid on", day: $day)
            NoteField(label: form.memoLabel, placeholder: "", text: $memo, identifier: "payBackMemo")
        }
    }
}

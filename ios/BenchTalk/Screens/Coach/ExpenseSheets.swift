import SwiftUI

// The expense page's actions, one sheet each, as the web's panels. Each sends
// its fields with the web form's names and shows the server's refusal in place.

/// Runs a submit and closes the sheet when it worked, or keeps the reason
@MainActor
private func send(_ body: ExpenseBody, submit: @escaping (ExpenseBody) async -> String?, busy: Binding<Bool>, error: Binding<String?>, dismiss: DismissAction) {
    busy.wrappedValue = true
    Task {
        let refused = await submit(body)
        busy.wrappedValue = false
        error.wrappedValue = refused
        if refused == nil { dismiss() }
    }
}

/// A sheet with no amount to show on its button (who shares it, games, details, settle)
struct FormSheet<Fields: View>: View {
    let title: String
    let intro: String?
    let button: String
    let enabled: Bool
    let error: String?
    let busy: Bool
    let identifier: String
    let submit: () -> Void
    @ViewBuilder let fields: () -> Fields
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let intro {
                        Text(intro).font(.btSmall).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                    }
                    fields()
                }
                .padding(20)
            }
            .safeAreaInset(edge: .bottom) {
                // Above the button, where the keyboard can't hide why it was refused
                VStack(spacing: 10) {
                    if let error { ErrorBanner(message: error) }
                    Button(action: submit) { BusyLabel(title: button, busy: busy) }
                        .buttonStyle(.btPrimary)
                        .disabled(!enabled || busy)
                        .accessibilityIdentifier(identifier)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(.bar)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(ScreenGround())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                KeyboardDone()
            }
        }
        .presentationDetents([.large])
    }
}

/// A labelled menu of choices ("Paid from", "Who's covering it")
struct OptionMenu: View {
    let label: String
    let options: [(id: String, label: String)]
    @Binding var selection: String
    var identifier: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.btLabel).foregroundStyle(Palette.ink)
            Menu {
                Picker(label, selection: $selection) {
                    ForEach(options, id: \.id) { option in Text(option.label).tag(option.id) }
                }
            } label: {
                HStack {
                    Text(options.first { $0.id == selection }?.label ?? "Pick one")
                        .font(.btBody).foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down").font(.footnote).foregroundStyle(Palette.muted)
                }
                .fieldFrame()
            }
            .accessibilityIdentifier(identifier)
        }
    }
}

// MARK: Settle up

struct SettleSheet: View {
    let page: ExpensePage
    let submit: (ExpenseBody) async -> String?
    @Environment(\.dismiss) private var dismiss
    @State private var confirmPaidOut = false
    @State private var error: String?
    @State private var busy = false

    var body: some View {
        let settle = page.settle
        let ready = settle?.ready == true
        FormSheet(
            title: "Settle up", intro: "Once it's all paid out and any deposit is back.", button: "Settle up",
            enabled: ready && (settle?.confirmPaidOut == nil || confirmPaidOut), error: error, busy: busy, identifier: "settleUp"
        ) {
            send(.action("settle", ["confirmPaidOut": .flag(confirmPaidOut)]), submit: submit, busy: $busy, error: $error, dismiss: dismiss)
        } fields: {
            if let settle {
                if !settle.ready, let message = settle.message {
                    Text(message).font(.btBody).foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true)
                }
                if let cost = settle.cost { Text(cost).font(.btBody).foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true) }
                if let rows = settle.rows, !rows.isEmpty {
                    Card {
                        VStack(spacing: 0) {
                            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                                if index > 0 { Divider().padding(.leading, 14) }
                                HStack(alignment: .firstTextBaseline) {
                                    Text(row.name).font(.btBody).foregroundStyle(Palette.ink)
                                    Spacer(minLength: 8)
                                    VStack(alignment: .trailing, spacing: 1) {
                                        Text(Money.format(row.finalCents)).font(.btBodyStrong).foregroundStyle(Palette.ink)
                                        if let change = row.change {
                                            Text(change).font(.btCaption).foregroundStyle(row.back ? Palette.success : Palette.danger)
                                        }
                                    }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                            }
                        }
                    }
                }
                if let outcome = settle.outcome { Text(outcome).font(.btSmall).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true) }
                if let confirm = settle.confirmPaidOut {
                    Toggle(isOn: $confirmPaidOut) { Text(confirm).font(.btSmall).fixedSize(horizontal: false, vertical: true) }
                        .padding(12)
                        .background(Palette.warningSoft, in: .rect(cornerRadius: 12))
                        .accessibilityIdentifier("confirmPaidOut")
                }
            }
        }
    }
}

// MARK: Who shares it

struct SharesSheet: View {
    let page: ExpensePage
    let submit: (ExpenseBody) async -> String?
    @Environment(\.dismiss) private var dismiss
    @State private var rows: [SharePick]
    @State private var error: String?
    @State private var busy = false

    init(page: ExpensePage, submit: @escaping (ExpenseBody) async -> String?) {
        self.page = page
        self.submit = submit
        _rows = State(initialValue: page.shares?.options.map(SharePick.init) ?? [])
    }

    var body: some View {
        let shares = page.shares
        let mode = shares?.mode ?? "split"
        FormSheet(
            title: "Who shares it", intro: shares?.hint, button: "Save", enabled: ShareEditor.problem(rows, mode: mode) == nil,
            error: error, busy: busy, identifier: "saveShares"
        ) {
            send(.action("shares", ShareEditor.fields(rows, mode: mode)), submit: submit, busy: $busy, error: $error, dismiss: dismiss)
        } fields: {
            if let shares {
                ShareEditor(rows: $rows, mode: mode, totalCents: shares.totalCents, roundUp: shares.rounding == "dollar", unitCents: shares.unitCents, cantGo: shares.cantGo)
                if let note = shares.note { Text(note).font(.btCaption).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true) }
            }
        }
    }
}

// MARK: Money out and in

struct PayOutSheet: View {
    let page: ExpensePage
    let submit: (ExpenseBody) async -> String?
    @Environment(\.dismiss) private var dismiss
    @State private var amount: String
    @State private var fee = ""
    @State private var paidFrom = "cash"
    @State private var method = "card"
    @State private var day: Date
    @State private var memo = ""
    @State private var error: String?
    @State private var busy = false
    @State private var clientKey = "ios-\(UUID().uuidString)"

    init(page: ExpensePage, submit: @escaping (ExpenseBody) async -> String?) {
        self.page = page
        self.submit = submit
        _amount = State(initialValue: page.payOut.suggestedCents.map(Money.plain) ?? "")
        _day = State(initialValue: APIDate.day(page.today) ?? .now)
    }

    var body: some View {
        MoneySheet(title: "Pay out", intro: page.payOut.hint, button: "Record it", cents: AmountField.cents(amount), error: error, busy: busy, identifier: "recordPayOut") {
            var body = ExpenseBody.action("expense", [
                "cents": .text(AmountField.typed(amount)), "paidBy": .text(paidFrom), "method": .text(method),
                "occurredOn": .text(ShortDay.iso(day)), "clientKey": .text(clientKey),
            ])
            body.text("feeCents", fee.isEmpty ? nil : AmountField.typed(fee))
            body.text("memo", memo)
            send(body, submit: submit, busy: $busy, error: $error, dismiss: dismiss)
        } fields: {
            AmountField(label: "Amount charged", amount: $amount, identifier: "payOutAmount")
            VStack(alignment: .leading, spacing: 4) {
                AmountField(label: "Of that, a fee (optional)", amount: $fee, identifier: "payOutFee")
                Text("A card or service fee, if any.").font(.btCaption).foregroundStyle(Palette.muted)
            }
            VStack(alignment: .leading, spacing: 4) {
                OptionMenu(label: "Paid from", options: page.payOut.paidFrom.map { ($0.id, $0.label) }, selection: $paidFrom, identifier: "paidFrom")
                Text("If someone paid it themselves, the team owes them until you pay them back.").font(.btCaption).foregroundStyle(Palette.muted)
            }
            MethodPicker(methods: page.methods, method: $method)
            DayField(label: "Paid", day: $day)
            NoteField(label: "Note for staff", placeholder: "Check to Quartz Hill AYSO", text: $memo, identifier: "payOutMemo")
        }
    }
}

struct ContributeSheet: View {
    let page: ExpensePage
    let submit: (ExpenseBody) async -> String?
    @Environment(\.dismiss) private var dismiss
    @State private var amount: String
    @State private var from: String
    @State private var payerName = ""
    @State private var method = "venmo"
    @State private var day: Date
    @State private var memo = ""
    @State private var error: String?
    @State private var busy = false
    @State private var clientKey = "ios-\(UUID().uuidString)"

    init(page: ExpensePage, submit: @escaping (ExpenseBody) async -> String?) {
        self.page = page
        self.submit = submit
        _amount = State(initialValue: page.contribute?.suggestedCents.map(Money.plain) ?? "")
        _from = State(initialValue: page.contribute?.from.first?.id ?? "cash")
        _day = State(initialValue: APIDate.day(page.today) ?? .now)
    }

    private var newMoney: Bool { page.contribute?.from.first { $0.id == from }?.newMoney ?? true }

    var body: some View {
        MoneySheet(
            title: "Cover part of the cost", intro: page.contribute?.hint, button: "Cover it", cents: AmountField.cents(amount),
            error: error, busy: busy, identifier: "coverIt"
        ) {
            var body = ExpenseBody.action("contribute", [
                "cents": .text(AmountField.typed(amount)), "from": .text(from), "occurredOn": .text(ShortDay.iso(day)), "clientKey": .text(clientKey),
            ])
            if newMoney {
                body["method"] = .text(method)
                body.text("payerName", payerName)
            }
            body.text("memo", memo)
            send(body, submit: submit, busy: $busy, error: $error, dismiss: dismiss)
        } fields: {
            AmountField(label: "Amount", amount: $amount, identifier: "coverAmount")
            VStack(alignment: .leading, spacing: 4) {
                OptionMenu(label: "Who's covering it", options: (page.contribute?.from ?? []).map { ($0.id, $0.label) }, selection: $from, identifier: "coverFrom")
                Text("Taking it from money the team owes someone means the team pays them back that much less.").font(.btCaption).foregroundStyle(Palette.muted)
            }
            if newMoney {
                NoteField(label: "From", placeholder: "Acme Plumbing", text: $payerName, identifier: "coverPayer")
                MethodPicker(methods: page.methods, method: $method)
            }
            DayField(label: "When", day: $day)
            NoteField(label: "Note for staff", placeholder: "Covering the card fee", text: $memo, identifier: "coverMemo")
        }
    }
}

struct RefundReceivedSheet: View {
    let page: ExpensePage
    let submit: (ExpenseBody) async -> String?
    @Environment(\.dismiss) private var dismiss
    @State private var amount = ""
    @State private var method = "check"
    @State private var day: Date
    @State private var memo = ""
    @State private var error: String?
    @State private var busy = false
    @State private var clientKey = "ios-\(UUID().uuidString)"

    init(page: ExpensePage, submit: @escaping (ExpenseBody) async -> String?) {
        self.page = page
        self.submit = submit
        _day = State(initialValue: APIDate.day(page.today) ?? .now)
    }

    var body: some View {
        MoneySheet(
            title: "Refund received", intro: "The hotel or tournament sent money back to the team. \(page.refundReceived?.hint ?? "")",
            button: "Record it", cents: AmountField.cents(amount), error: error, busy: busy, identifier: "recordRefund"
        ) {
            var body = ExpenseBody.action("vendorRefund", [
                "cents": .text(AmountField.typed(amount)), "method": .text(method), "occurredOn": .text(ShortDay.iso(day)), "clientKey": .text(clientKey),
            ])
            body.text("memo", memo)
            send(body, submit: submit, busy: $busy, error: $error, dismiss: dismiss)
        } fields: {
            AmountField(label: "Amount", amount: $amount, identifier: "refundAmount")
            MethodPicker(methods: page.methods, method: $method)
            DayField(label: "Arrived", day: $day)
            NoteField(label: "Note for staff", placeholder: "Referee deposit back", text: $memo, identifier: "refundMemo")
        }
    }
}

struct RefundFamiliesSheet: View {
    let page: ExpensePage
    let submit: (ExpenseBody) async -> String?
    @Environment(\.dismiss) private var dismiss
    @State private var picked: Set<String>
    @State private var mode = "split"
    @State private var amount = ""
    @State private var memo = ""
    @State private var error: String?
    @State private var busy = false
    @State private var clientKey = "ios-\(UUID().uuidString)"

    init(page: ExpensePage, submit: @escaping (ExpenseBody) async -> String?) {
        self.page = page
        self.submit = submit
        _picked = State(initialValue: Set(page.refundFamilies?.options.map(\.key) ?? []))
    }

    var body: some View {
        let refund = page.refundFamilies
        MoneySheet(
            title: refund?.title ?? "Refund families", intro: "Goes on their next invoice as money back.", button: "Refund them",
            cents: picked.isEmpty ? nil : AmountField.cents(amount), error: error, busy: busy, identifier: "refundThem"
        ) {
            var body = ExpenseBody.action("credit", [
                "member": .list((refund?.options ?? []).map(\.key).filter(picked.contains)), "mode": .text(mode),
                "cents": .text(AmountField.typed(amount)), "clientKey": .text(clientKey),
            ])
            body.text("memo", memo)
            send(body, submit: submit, busy: $busy, error: $error, dismiss: dismiss)
        } fields: {
            if let refund, refund.options.isEmpty {
                Text("Nobody has an invoiced share left to refund.").font(.btSmall).foregroundStyle(Palette.muted)
            }
            Card {
                VStack(spacing: 0) {
                    ForEach(refund?.options ?? []) { option in
                        Button {
                            if picked.contains(option.key) { picked.remove(option.key) } else { picked.insert(option.key) }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: picked.contains(option.key) ? "checkmark.square.fill" : "square")
                                    .font(.title3).foregroundStyle(picked.contains(option.key) ? Palette.primary : Palette.field)
                                Text(option.name).font(.btBody).foregroundStyle(Palette.ink)
                                Spacer(minLength: 8)
                                Text(Money.format(option.invoicedCents)).font(.btSmall).foregroundStyle(Palette.muted)
                            }
                            .frame(minHeight: 44)
                            .padding(.horizontal, 14)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(picked.contains(option.key) ? .isSelected : [])
                    }
                }
            }
            Picker("How much", selection: $mode) {
                Text("Split this total").tag("split")
                Text("This amount each").tag("each")
            }
            .pickerStyle(.segmented)
            Text(mode == "split" ? "In proportion to each share." : "The same amount for each one ticked.").font(.btCaption).foregroundStyle(Palette.muted)
            AmountField(label: "Amount", amount: $amount, identifier: "refundFamiliesAmount")
            NoteField(label: refund?.memoLabel ?? "Note", placeholder: "Referee deposit returned", text: $memo, identifier: "refundFamiliesMemo")
        }
    }
}

// MARK: Games and details

struct ExpenseGamesSheet: View {
    let page: ExpensePage
    let submit: (ExpenseBody) async -> String?
    @Environment(\.dismiss) private var dismiss
    @State private var picked: Set<String>
    @State private var error: String?
    @State private var busy = false

    init(page: ExpensePage, submit: @escaping (ExpenseBody) async -> String?) {
        self.page = page
        self.submit = submit
        _picked = State(initialValue: Set(page.games.filter { $0.linked == true }.map(\.id)))
    }

    var body: some View {
        FormSheet(
            title: "Games",
            intro: "Which games it's for: shows the cost on your schedule and each family's share on theirs. "
                + "Then Match RSVPs in Who shares it leaves off anyone who can't make them.",
            button: "Save", enabled: true, error: error, busy: busy, identifier: "saveGames"
        ) {
            send(.action("games", ["gameId": .list(Array(picked))]), submit: submit, busy: $busy, error: $error, dismiss: dismiss)
        } fields: {
            if page.games.isEmpty {
                Text("No games on the schedule yet.").font(.btSmall).foregroundStyle(Palette.muted)
            }
            Card {
                VStack(spacing: 0) {
                    ForEach(page.games) { game in
                        Button {
                            if picked.contains(game.id) { picked.remove(game.id) } else { picked.insert(game.id) }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: picked.contains(game.id) ? "checkmark.square.fill" : "square")
                                    .font(.title3).foregroundStyle(picked.contains(game.id) ? Palette.primary : Palette.field)
                                Text(game.label).font(.btBody).foregroundStyle(Palette.ink)
                                Spacer(minLength: 0)
                            }
                            .frame(minHeight: 44)
                            .padding(.horizontal, 14)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(picked.contains(game.id) ? .isSelected : [])
                        .accessibilityIdentifier("game-\(game.label)")
                    }
                }
            }
        }
    }
}

struct EditExpenseSheet: View {
    let page: ExpensePage
    let submit: (ExpenseBody) async -> String?
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var category: String
    @State private var hasDue: Bool
    @State private var due: Date
    @State private var details: String
    @State private var refundable: Bool
    @State private var refundableAmount: String
    @State private var total: String
    @State private var roundUp: Bool
    @State private var error: String?
    @State private var busy = false

    init(page: ExpensePage, submit: @escaping (ExpenseBody) async -> String?) {
        self.page = page
        self.submit = submit
        _name = State(initialValue: page.name)
        _category = State(initialValue: page.category)
        _hasDue = State(initialValue: page.dueDate != nil)
        _due = State(initialValue: page.dueDate.flatMap { APIDate.day($0) } ?? APIDate.day(page.today) ?? .now)
        _details = State(initialValue: page.details ?? "")
        _refundable = State(initialValue: page.refundable)
        _refundableAmount = State(initialValue: page.refundableCents.map(Money.plain) ?? "")
        _total = State(initialValue: page.edit.totalCents.map(Money.plain) ?? "")
        _roundUp = State(initialValue: page.edit.roundUp)
    }

    private var ready: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && (!page.edit.totalEditable || AmountField.cents(total) != nil)
            && (!refundable || refundableAmount.isEmpty || AmountField.cents(refundableAmount) != nil)
    }

    var body: some View {
        FormSheet(title: "Edit details", intro: nil, button: "Save", enabled: ready, error: error, busy: busy, identifier: "saveExpense") {
            var body = ExpenseBody.action("edit", ["category": .text(category), "refundable": .flag(refundable)])
            body.text("name", name)
            body.text("details", details)
            body["dueDate"] = hasDue ? .text(ShortDay.iso(due)) : .text("")
            if refundable { body.text("refundableCents", refundableAmount.isEmpty ? nil : AmountField.typed(refundableAmount)) }
            if page.edit.totalEditable {
                body["total"] = .text(AmountField.typed(total))
                body["rounding"] = .text(roundUp ? "dollar" : "cent")
            }
            send(body, submit: submit, busy: $busy, error: $error, dismiss: dismiss)
        } fields: {
            NoteField(label: "What it's for", placeholder: "Surf Cup hotel", text: $name, identifier: "editName")
            CategoryPicker(categories: page.categories, category: $category)
            Toggle("Due date", isOn: $hasDue.animation()).font(.btLabel)
            if hasDue { DatePicker("Due", selection: $due, displayedComponents: .date).font(.btLabel) }
            NoteField(label: page.edit.detailsLabel, placeholder: "Entry fee plus the $400 referee deposit", text: $details, identifier: "editDetails")
            RefundableFields(refundable: $refundable, amount: $refundableAmount)
            if page.edit.totalEditable {
                AmountField(label: "Total", amount: $total, identifier: "editTotal")
                Toggle("Round shares up to the dollar", isOn: $roundUp).font(.btLabel)
            }
            if let locked = page.edit.totalLocked {
                Text(locked).font(.btCaption).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

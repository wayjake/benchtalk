import SwiftUI

/// A Venmo or Zelle payment that arrived by email: who paid, how much, any
/// warning, who it's for (matched or picked), Record it and Dismiss.
struct ReceivedPaymentCard: View {
    let payment: ReceivedPayment
    let families: [FinanceFamily]
    let busy: Bool
    let record: (String) -> Void
    let dismiss: () -> Void
    @State private var familyKey: String

    init(payment: ReceivedPayment, families: [FinanceFamily], busy: Bool, record: @escaping (String) -> Void, dismiss: @escaping () -> Void) {
        self.payment = payment
        self.families = families
        self.busy = busy
        self.record = record
        self.dismiss = dismiss
        _familyKey = State(initialValue: payment.familyKey ?? "")
    }

    private var picked: FinanceFamily? { families.first { $0.key == familyKey } }

    /// How it was matched, or that someone else was picked, then whether a receipt goes out
    private var hint: String {
        let how: String = if familyKey.isEmpty {
            payment.unmatchedHint
        } else if familyKey == payment.familyKey, let match = payment.matchHint {
            match
        } else if payment.familyKey != nil {
            "You picked someone else: it's recorded for them."
        } else {
            ""
        }
        return [how, payment.alsoConfirms ?? "", picked?.receiptNote ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
    }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                (Text(payment.payerName).font(.btBodyStrong) + Text(" paid you ") + Text(Money.format(payment.amountCents)).font(.btBodyStrong)
                    + Text(" on \(payment.providerLabel)\(payment.paidOn.map { " on \(ShortDay.text($0))" } ?? "")."))
                    .font(.btBody)
                    .foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let note = payment.note {
                    Text("“\(note)”").font(.btSmall).foregroundStyle(Palette.muted)
                }
                ForEach(payment.warnings, id: \.self) { warning in
                    Text(warning)
                        .font(.btSmall)
                        .foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Palette.warningSoft, in: .rect(cornerRadius: 10))
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Who it's for").font(.btLabel).foregroundStyle(Palette.ink)
                    Menu {
                        Picker("Who it's for", selection: $familyKey) {
                            ForEach(families.filter { !$0.staff }) { family in Text(family.name).tag(family.key) }
                            if families.contains(where: \.staff) {
                                Divider()
                                ForEach(families.filter(\.staff)) { family in Text(family.name).tag(family.key) }
                            }
                        }
                    } label: {
                        HStack {
                            Text(picked?.name ?? "Pick someone").font(.btBody).foregroundStyle(picked == nil ? Palette.muted : Palette.ink)
                            Spacer()
                            Image(systemName: "chevron.up.chevron.down").font(.footnote).foregroundStyle(Palette.muted)
                        }
                        .fieldFrame()
                    }
                    .accessibilityIdentifier("whoFor-\(payment.payerName)")
                    if !hint.isEmpty {
                        Text(hint).font(.btCaption).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Button { record(familyKey) } label: { BusyLabel(title: "Record it", busy: busy) }
                    .buttonStyle(.btPrimary)
                    .disabled(familyKey.isEmpty || busy)
                    .accessibilityIdentifier("recordIt-\(payment.payerName)")
                Button("Not a team payment: dismiss", action: dismiss)
                    .buttonStyle(.btQuiet)
                    .disabled(busy)
                    .accessibilityIdentifier("dismissPayment-\(payment.payerName)")
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
    }
}

/// "Dec 3", from a calendar day
nonisolated enum ShortDay {
    static func text(_ day: String) -> String {
        guard let date = APIDate.day(day) else { return day }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }

    /// "Sat, Dec 5", for a game
    static func weekday(_ day: String) -> String {
        guard let date = APIDate.day(day) else { return day }
        return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    /// "2026-12-21" for a picked day, where the phone is
    static func iso(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}

// MARK: Form pieces

/// Dollars typed with the phone's decimal pad, read as the server reads them
struct AmountField: View {
    let label: String
    @Binding var amount: String
    var identifier = "amount"

    static func cents(_ amount: String) -> Int? {
        Money.parse(Money.normalized(amount, decimalSeparator: Locale.current.decimalSeparator ?? ".")).flatMap { $0 > 0 ? $0 : nil }
    }

    /// What goes to the server: dollars with a point
    static func typed(_ amount: String) -> String {
        Money.normalized(amount, decimalSeparator: Locale.current.decimalSeparator ?? ".")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.btLabel).foregroundStyle(Palette.ink)
            HStack(spacing: 4) {
                Text("$").font(.btBody).foregroundStyle(Palette.muted)
                TextField("85.00", text: $amount)
                    .keyboardType(.decimalPad)
                    .font(.btBody)
                    .accessibilityIdentifier(identifier)
                    .accessibilityLabel(label)
            }
            .fieldFrame()
            if !amount.isEmpty && Self.cents(amount) == nil {
                Text("Enter dollars, like 85 or 85.50").font(.btCaption).foregroundStyle(Palette.danger)
            }
        }
    }
}

/// Venmo, Zelle, cash, check, card, other: all in view, one tap
struct MethodPicker: View {
    let methods: [PaymentMethodOption]
    @Binding var method: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("How").font(.btLabel).foregroundStyle(Palette.ink)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
                ForEach(methods) { option in
                    let isPicked = option.id == method
                    Button { method = option.id } label: {
                        Text(option.label)
                            .font(.btLabel)
                            .foregroundStyle(isPicked ? Palette.onPrimary : Palette.ink)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(isPicked ? Palette.primary : Palette.surface, in: .rect(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(isPicked ? Palette.primary : Palette.field, lineWidth: 1))
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isPicked ? .isSelected : [])
                    .accessibilityIdentifier("method-\(option.label)")
                }
            }
        }
    }
}

/// A short optional line ("Paid by someone else", "Note for staff")
struct NoteField: View {
    let label: String
    let placeholder: String
    @Binding var text: String
    var identifier: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.btLabel).foregroundStyle(Palette.ink)
            TextField(placeholder, text: $text, axis: .vertical)
                .font(.btBody)
                .lineLimit(1...3)
                .fieldFrame()
                .accessibilityIdentifier(identifier)
        }
    }
}

/// The frame every Finances form shares: a scrolling form, its error, and the
/// button above the keyboard showing the amount as understood.
struct MoneySheet<Fields: View>: View {
    let title: String
    let intro: String?
    let button: String
    let cents: Int?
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
                    Button(action: submit) {
                        BusyLabel(title: cents.map { "\(button): \(Money.format($0))" } ?? button, busy: busy)
                    }
                    .buttonStyle(.btPrimary)
                    .disabled(cents == nil || busy)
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

/// Done above the keyboard: the decimal pad has no return key to put it away
struct KeyboardDone: ToolbarContent {
    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Done") {
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            }
            .accessibilityIdentifier("keyboardDone")
        }
    }
}

/// The day it arrived or was paid, today unless changed
struct DayField: View {
    let label: String
    @Binding var day: Date

    var body: some View {
        DatePicker(label, selection: $day, in: ...Date.now.addingTimeInterval(86_400), displayedComponents: .date)
            .font(.btLabel)
            .foregroundStyle(Palette.ink)
            .accessibilityIdentifier("day")
    }
}

// MARK: Confirm it arrived

/// A family's "I sent a payment": what actually arrived, how, when, and a receipt.
struct ConfirmClaimSheet: View {
    let claim: PaymentClaim
    let methods: [PaymentMethodOption]
    let confirm: (FinanceAction) async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var amount: String
    @State private var method: String
    @State private var day: Date
    @State private var receipt: Bool
    @State private var busy = false
    /// Made once per form, so a retry records once
    @State private var clientKey = "ios-\(UUID().uuidString)"

    init(claim: PaymentClaim, methods: [PaymentMethodOption], today: String, confirm: @escaping (FinanceAction) async -> Void) {
        self.claim = claim
        self.methods = methods
        self.confirm = confirm
        _amount = State(initialValue: Money.plain(claim.amountCents))
        _method = State(initialValue: claim.method)
        _day = State(initialValue: APIDate.day(today) ?? .now)
        _receipt = State(initialValue: claim.receiptNote == nil)
    }

    var body: some View {
        MoneySheet(
            title: "Confirm it arrived",
            intro: "\(claim.from) says they sent \(Money.format(claim.amountCents)) for \(claim.forNames.joined(separator: " and ")). Record what actually arrived.",
            button: "Record it", cents: AmountField.cents(amount), error: nil, busy: busy, identifier: "confirmArrived"
        ) {
            busy = true
            Task {
                await confirm(.confirmClaim(claim.id, amount: AmountField.typed(amount), method: method, day: ShortDay.iso(day), receipt: receipt, clientKey: clientKey))
                busy = false
                dismiss()
            }
        } fields: {
            AmountField(label: "What arrived", amount: $amount, identifier: "arrivedAmount")
            MethodPicker(methods: methods, method: $method)
            DayField(label: "Arrived", day: $day)
            ReceiptToggle(on: $receipt, note: claim.receiptNote)
        }
    }
}

/// "Email the family a receipt", off with the reason when there's no email on file
struct ReceiptToggle: View {
    @Binding var on: Bool
    let note: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle("Email them a receipt", isOn: $on)
                .font(.btLabel)
                .disabled(note != nil)
                .accessibilityIdentifier("receiptToggle")
            if let note { Text(note).font(.btCaption).foregroundStyle(Palette.muted) }
        }
    }
}

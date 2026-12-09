import SwiftUI

/// The family Finances tab: on each team, what they owe (or are owed back)
/// and how to pay it, payments they said they sent, invoices, their shares and
/// history, as the web's family Finances page (app/routes/family.money.tsx).
struct FinancesView: View {
    let me: Me
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @State private var model: FinancesModel?
    @State private var claiming: TeamMoney?

    var body: some View {
        NavigationStack {
            Group {
                if let model { content(model) } else { Color.clear }
            }
            .background(ScreenGround())
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Lockup(tile: 32).fixedSize() }
                    .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .topBarTrailing) { AccountMenu(me: me) }
            }
        }
        .task {
            if model == nil { model = FinancesModel(app: app) }
            await model?.load()
        }
        // Back from Venmo or the bank's app; an open "I sent a payment" stays open
        .onChange(of: scenePhase) { _, now in
            if now == .active { Task { await model?.load() } }
        }
        .sheet(item: $claiming) { team in
            if let model, let finances = model.finances {
                ClaimSheet(team: team, methods: finances.methods, model: model)
            }
        }
    }

    @ViewBuilder
    private func content(_ model: FinancesModel) -> some View {
        if let finances = model.finances {
            page(finances, model: model)
        } else if let error = model.loadError {
            CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load your finances", message: error) {
                Button {
                    Task { await model.load() }
                } label: {
                    BusyLabel(title: "Try again", busy: model.loading)
                }
                .buttonStyle(.btPrimary)
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func page(_ finances: FamilyFinances, model: FinancesModel) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Finances")
                        .font(.btDisplay)
                        .foregroundStyle(Palette.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text("What you owe the team, what you've paid, and anything coming back to you.")
                        .font(.btSmall)
                        .foregroundStyle(Palette.muted)
                }
                .padding(.horizontal, 4)
                .padding(.top, 8)

                if app.updateAvailable { UpdateAvailableCard() }

                if finances.teams.isEmpty {
                    CenteredCard(systemImage: "creditcard", title: "Nothing to pay yet",
                                 message: "When the coach sends an invoice, it shows up here.")
                }

                ForEach(finances.teams) { team in
                    TeamMoneySection(team: team, showTeam: finances.multipleTeams, model: model) {
                        claiming = team
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .refreshable { await model.load() }
        .alert("That didn't work", isPresented: Binding(get: { model.actionError != nil }, set: { if !$0 { model.actionError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.actionError ?? "")
        }
    }
}

/// One team's money: the amount and how to pay, invoices, shares, history.
struct TeamMoneySection: View {
    let team: TeamMoney
    let showTeam: Bool
    let model: FinancesModel
    let onClaim: () -> Void
    @State private var showHistory = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if showTeam {
                Text(team.teamName).font(.btTitle).foregroundStyle(Palette.ink).padding(.horizontal, 4)
                    .accessibilityAddTraits(.isHeader)
            }
            Card { summary.padding(20) }

            if !team.invoices.isEmpty {
                sectionTitle("Invoices")
                ForEach(team.invoices) { InvoiceCardView(invoice: $0) }
            }

            if !team.shares.isEmpty {
                Card {
                    Text("Your shares").font(.btBodyStrong).foregroundStyle(Palette.ink)
                        .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 4)
                    ForEach(Array(team.shares.enumerated()), id: \.element.id) { index, share in
                        if index > 0 { Divider().overlay(Palette.line) }
                        ShareRowView(share: share)
                    }
                }
            }

            if !team.history.isEmpty {
                Button {
                    withAnimation(.snappy) { showHistory.toggle() }
                } label: {
                    Text(showHistory ? "Hide history" : "Show history")
                        .font(.btLabel)
                        .foregroundStyle(Palette.primary)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .padding(.horizontal, 4)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("showHistory")
                if showHistory {
                    Card {
                        ForEach(Array(team.history.enumerated()), id: \.element.id) { index, row in
                            if index > 0 { Divider().overlay(Palette.line) }
                            HistoryRowView(row: row)
                        }
                    }
                }
            }
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text).font(.btBodyStrong).foregroundStyle(Palette.ink).padding(.horizontal, 4).padding(.top, 4)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private var summary: some View {
        VStack(alignment: .leading, spacing: 16) {
            if team.nothingYet {
                Text("Nothing to pay yet. When the coach sends an invoice, it shows up here.")
                    .font(.btBody).foregroundStyle(Palette.muted)
            } else if team.owedCents > 0 {
                VStack(alignment: .leading, spacing: 2) {
                    Text("You owe").font(.btSmall).foregroundStyle(Palette.muted)
                    Text(Money.format(team.owedCents)).font(.btDisplay).foregroundStyle(Palette.ink)
                        .accessibilityIdentifier("owed")
                }
                PayOptionsView(pay: team.pay, cents: team.owedCents)
            } else if team.dueBackCents > 0 {
                VStack(alignment: .leading, spacing: 2) {
                    Text("The team owes you").font(.btSmall).foregroundStyle(Palette.muted)
                    Text(Money.format(team.dueBackCents)).font(.btDisplay).foregroundStyle(Palette.success)
                    Text("The coach pays it back, or it counts toward your next invoice.")
                        .font(.btSmall).foregroundStyle(Palette.muted)
                }
            } else {
                Label("You're all paid up.", systemImage: "checkmark.circle.fill")
                    .font(.btBodyStrong).foregroundStyle(Palette.success)
            }

            ForEach(team.pending) { claim in
                PendingClaimRow(claim: claim, cancelling: model.cancelling.contains(claim.id)) {
                    Task { await model.cancel(claim) }
                }
            }

            if team.claim != nil {
                Divider().overlay(Palette.line)
                Button("I sent a payment", action: onClaim)
                    .buttonStyle(.btRaised)
                    .accessibilityIdentifier("sentPayment")
            }
        }
    }
}

/// How to pay: a button per Venmo account, and Zelle details to copy.
struct PayOptionsView: View {
    let pay: PayInfo
    let cents: Int

    var body: some View {
        let venmo = pay.accounts.filter(\.isVenmo)
        let zelle = pay.accounts.filter(\.isZelle)
        VStack(alignment: .leading, spacing: 16) {
            if pay.accounts.isEmpty {
                Text("Pay the coach the way they asked (cash, check, Venmo or Zelle), then tell them below.")
                    .font(.btSmall).foregroundStyle(Palette.muted)
            }
            if !venmo.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(venmo) { account in
                        if let url = account.payURL {
                            Link(destination: url) {
                                Text("Pay \(Money.format(cents)) on Venmo\(venmo.count > 1 ? " to \(account.label)" : "")")
                            }
                            .buttonStyle(.btPrimary)
                            .accessibilityIdentifier("payVenmo")
                        }
                    }
                    Text("Or send it yourself to \(venmo.map(\.label).joined(separator: " or ")) with the note below, so the coach knows it's from you.")
                        .font(.btSmall).foregroundStyle(Palette.muted)
                    FlowCopies(items: venmo.map { CopyItem(text: $0.label) } + [CopyItem(text: pay.note)])
                }
            }
            ForEach(Array(zelle.enumerated()), id: \.element.id) { index, account in
                if !venmo.isEmpty || index > 0 { Divider().overlay(Palette.line) }
                VStack(alignment: .leading, spacing: 8) {
                    Text(!venmo.isEmpty || index > 0 ? "Or pay with Zelle" : "Pay with Zelle")
                        .font(.btBodyStrong).foregroundStyle(Palette.ink)
                    Text("In your bank's app, send \(Money.format(cents)) with Zelle to \(account.label)\(account.name.map { " (\($0))" } ?? ""). Put the note in the memo, so the coach knows it's from you.")
                        .font(.btSmall).foregroundStyle(Palette.muted)
                    FlowCopies(items: [CopyItem(text: Money.plain(cents), label: Money.format(cents)), CopyItem(text: account.handle), CopyItem(text: pay.note)])
                }
            }
        }
    }
}

struct CopyItem: Identifiable {
    let text: String
    var label: String?
    var id: String { text }
}

/// Things to copy, wrapping onto as many lines as they need.
struct FlowCopies: View {
    let items: [CopyItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(items) { CopyChip(text: $0.text, label: $0.label) }
        }
    }
}

/// Tap to copy: shows a check for a moment.
struct CopyChip: View {
    let text: String
    var label: String?
    @State private var copied = false

    var body: some View {
        Button {
            UIPasteboard.general.string = text
            copied = true
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                copied = false
            }
        } label: {
            HStack(spacing: 6) {
                Text(label ?? text).font(.btLabel.monospaced()).foregroundStyle(Palette.ink).lineLimit(2)
                Image(systemName: copied ? "checkmark.circle.fill" : "doc.on.doc")
                    .foregroundStyle(copied ? Palette.success : Palette.muted)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(Palette.surface2, in: .rect(cornerRadius: 10))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(copied ? "Copied \(label ?? text)" : "Copy \(label ?? text)")
    }
}

/// "You sent $50.00 on Zelle. Waiting for the coach to confirm it arrived."
struct PendingClaimRow: View {
    let claim: PendingClaim
    let cancelling: Bool
    let onCancel: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: "hourglass").foregroundStyle(Palette.warning).accessibilityHidden(true)
            Text("You sent \(Money.format(claim.amountCents)) on \(claim.methodLabel). Waiting for the coach to confirm it arrived.")
                .font(.btSmall).foregroundStyle(Palette.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onCancel) {
                Text("Cancel").font(.btLabel).foregroundStyle(Palette.ink)
                    .padding(.horizontal, 12).frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(cancelling)
            .accessibilityLabel("Cancel: you sent \(Money.format(claim.amountCents)) on \(claim.methodLabel)")
        }
        .padding(12)
        .background(Palette.warningSoft, in: .rect(cornerRadius: 14))
    }
}

/// One invoice: open ones start expanded.
struct InvoiceCardView: View {
    let invoice: FamilyInvoice
    @State private var expanded: Bool

    init(invoice: FamilyInvoice) {
        self.invoice = invoice
        _expanded = State(initialValue: invoice.isOpen)
    }

    var body: some View {
        Card {
            Button {
                withAnimation(.snappy) { expanded.toggle() }
            } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Invoice #\(invoice.number)").font(.btBodyStrong).foregroundStyle(Palette.ink)
                        Text(ScheduleFormat.shortDate(invoice.issuedOn)).font(.btCaption).foregroundStyle(Palette.muted)
                    }
                    Spacer(minLength: 8)
                    Chip(text: invoice.label, tone: tone)
                    Text(Money.signed(invoice.totalCents)).font(.btBodyStrong)
                        .foregroundStyle(invoice.totalCents < 0 ? Palette.success : Palette.ink)
                    Image(systemName: "chevron.down").font(.btCaption).foregroundStyle(Palette.subtle)
                        .rotationEffect(.degrees(expanded ? 0 : -90))
                }
                .padding(.horizontal, 20)
                .frame(minHeight: 60)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(expanded ? "Expanded" : "Collapsed")

            if expanded {
                Divider().overlay(Palette.line)
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(invoice.lines) { line in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(line.label).font(.btSmall).foregroundStyle(Palette.muted)
                                if let refundable = line.refundableText {
                                    Text(refundable).font(.btCaption).foregroundStyle(Palette.subtle)
                                }
                            }
                            Spacer(minLength: 8)
                            Text(Money.signed(line.amountCents)).font(.btSmall)
                                .foregroundStyle(line.amountCents < 0 ? Palette.success : Palette.ink)
                        }
                    }
                    if let footnote = invoice.footnote {
                        Text(footnote).font(.btCaption).foregroundStyle(Palette.muted).padding(.top, 4)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
        }
    }

    private var tone: Chip.Tone {
        switch invoice.status {
        case "paid", "moneyBack": .success
        case "partPaid": .warning
        default: .danger
        }
    }
}

struct ShareRowView: View {
    let share: ShareRow

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                (Text("Your share of ").foregroundStyle(Palette.muted) + Text(share.itemName).foregroundStyle(Palette.ink)
                    + Text(share.kidName.map { "  \($0)" } ?? "").foregroundStyle(Palette.muted))
                    .font(.btBodyStrong)
                Spacer(minLength: 8)
                Text(Money.format(share.chargedCents)).font(.btBodyStrong).foregroundStyle(Palette.ink)
            }
            if let details = share.details { Text(details).font(.btSmall).foregroundStyle(Palette.muted) }
            if let refundable = share.refundableText { Text(refundable).font(.btSmall).foregroundStyle(Palette.muted) }
            HStack(spacing: 6) {
                Chip(text: share.label, tone: share.status == "owed" ? .danger : .success)
                if share.coveredCents > 0 && share.coveredCents < share.chargedCents {
                    Chip(text: "\(Money.format(share.coveredCents)) covered by the team")
                }
                if share.refundedCents > 0 { Chip(text: "\(Money.format(share.refundedCents)) refunded", tone: .primary) }
                if let due = share.dueDate {
                    Text("Due \(ScheduleFormat.shortDate(due))").font(.btCaption).foregroundStyle(Palette.muted)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }
}

struct HistoryRowView: View {
    let row: HistoryRow

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                (Text(row.text).foregroundStyle(Palette.ink) + Text(row.kidName.map { " · \($0)" } ?? "").foregroundStyle(Palette.muted))
                    .font(.btSmall)
                if let memo = row.memo { Text(memo).font(.btSmall).foregroundStyle(Palette.muted) }
                Text(ScheduleFormat.shortDate(row.occurredOn)).font(.btCaption).foregroundStyle(Palette.muted)
            }
            Spacer(minLength: 8)
            Text(Money.signed(row.amountCents)).font(.btBodyStrong)
                .foregroundStyle(row.amountCents < 0 ? Palette.success : Palette.ink)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }
}

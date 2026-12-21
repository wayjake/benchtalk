import SwiftUI

/// Where an expense opens from the Finances tab
struct ExpenseRoute: Hashable {
    let id: String
    let name: String
}

/// One expense (finances.expenses), as the web's page: what it is, Settled up
/// with Reopen, Match the total, the four figures, what to do (Settle up, Who
/// shares it, Pay out, Cover part of the cost, Refund received, Refund
/// families, Games, Edit details), each person (opening their page), History
/// with Undo, and the receipts kept with it.
struct ExpenseView: View {
    let team: StaffTeam
    let route: ExpenseRoute
    /// The Finances tab reloads when something changed here
    let changed: () -> Void
    @Environment(AppModel.self) private var app
    @State private var page: ExpensePage?
    @State private var loadError: String?
    @State private var actionError: String?
    @State private var busy: String?
    @State private var sheet: ExpenseSheet?
    @State private var undoing: ExpenseHistoryRow?
    @State private var deletingFile: ExpenseFile?

    var body: some View {
        Group {
            if let page {
                content(page)
            } else if let loadError {
                CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load this expense", message: loadError) {
                    Button("Try again") { Task { await load() } }.buttonStyle(.btPrimary)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(ScreenGround())
        .navigationTitle(page?.name ?? route.name)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .sheet(item: $sheet) { which in
            if let page { sheetView(which, page: page) }
        }
        .confirmationDialog("Undo this?", isPresented: Binding(get: { undoing != nil }, set: { if !$0 { undoing = nil } }), titleVisibility: .visible, presenting: undoing) { row in
            Button("Undo it", role: .destructive) {
                Task { _ = await act(.action("reverse", ["txnId": .text(row.txnId), "clientKey": .text("ios-undo-\(row.txnId)")]), row: row.txnId) }
            }
                .accessibilityIdentifier("confirmUndo")
            Button("Keep it", role: .cancel) {}
        } message: { row in
            Text("\(row.text), \(Money.signed(row.amountCents)). It stays in the history, crossed out, with an entry that undoes it.")
        }
        .confirmationDialog(
            "Delete this file?", isPresented: Binding(get: { deletingFile != nil }, set: { if !$0 { deletingFile = nil } }),
            titleVisibility: .visible, presenting: deletingFile
        ) { file in
            Button("Delete it", role: .destructive) { Task { _ = await act(.action("deleteFile", ["fileId": .text(file.id)]), row: file.id) } }
                .accessibilityIdentifier("confirmDeleteFile")
            Button("Keep it", role: .cancel) {}
        } message: { file in
            Text("\(file.name) is removed from this expense for good.")
        }
    }

    private func content(_ page: ExpensePage) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header(page)
                if let actionError { ErrorBanner(message: actionError) }
                if let note = page.settledNote { settledCard(note) }
                if let match = page.matchTotal { matchCard(match) }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(page.figures) { figure in ExpenseFigureCard(figure: figure) }
                }
                actions(page)
                people(page)
                history(page)
                files(page)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .refreshable { await load() }
    }

    private func header(_ page: ExpensePage) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(page.name).font(.btDisplay).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
            FlowChips(page: page)
            if let details = page.details {
                Text(details).font(.btSmall).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            }
            let linked = page.games.filter { $0.linked == true }
            if !linked.isEmpty {
                Label("For \(linked.map(\.label).joined(separator: ", "))", systemImage: "soccerball")
                    .font(.btSmall).foregroundStyle(Palette.muted)
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 8)
    }

    private func settledCard(_ note: ExpensePage.SettledNote) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Label { Text("Settled up.").font(.btBodyStrong) } icon: { Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.success) }
                Text(note.text).font(.btSmall).foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true)
                Text(note.hint).font(.btCaption).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                if note.canReopen {
                    Button { Task { _ = await act(.action("reopen"), row: "reopen") } } label: { BusyLabel(title: "Reopen", busy: busy == "reopen") }
                        .buttonStyle(.btQuiet)
                        .accessibilityIdentifier("reopen")
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func matchCard(_ match: ExpensePage.MatchTotal) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Text(match.title).font(.btBodyStrong).foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true)
                Text(match.hint).font(.btSmall).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                Button { Task { _ = await act(.action("matchTotal"), row: "matchTotal") } } label: { BusyLabel(title: match.button, busy: busy == "matchTotal") }
                    .buttonStyle(.btQuiet)
                    .accessibilityIdentifier("matchTotal")
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: What to do

    private func actions(_ page: ExpensePage) -> some View {
        var items: [(ExpenseSheet, String, String)] = []
        if page.settle != nil { items.append((.settle, "Settle up", "scale.3d")) }
        if page.shares != nil { items.append((.shares, "Who shares it", "person.3")) }
        items.append((.payOut, "Pay out", "arrow.right.circle"))
        if page.contribute != nil { items.append((.contribute, "Cover part of the cost", "hand.raised")) }
        if page.refundReceived != nil { items.append((.refundReceived, "Refund received", "arrow.uturn.left.circle")) }
        if let refund = page.refundFamilies { items.append((.refundFamilies, refund.title, "dollarsign.arrow.circlepath")) }
        items.append((.games, "Games", "calendar"))
        items.append((.edit, "Edit details", "pencil"))
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(items, id: \.0) { which, title, icon in
                Button { actionError = nil; sheet = which } label: {
                    Label(title, systemImage: icon)
                        .font(.btLabel)
                        .foregroundStyle(Palette.primaryInk)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        .padding(.horizontal, 12)
                        .background(Palette.surface, in: .rect(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Palette.line, lineWidth: 1))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("expenseAction-\(which.rawValue)")
            }
        }
    }

    @ViewBuilder
    private func sheetView(_ which: ExpenseSheet, page: ExpensePage) -> some View {
        let submit: (ExpenseBody) async -> String? = { body in await act(body, row: which.rawValue) }
        switch which {
        case .settle: SettleSheet(page: page, submit: submit)
        case .shares: SharesSheet(page: page, submit: submit)
        case .payOut: PayOutSheet(page: page, submit: submit)
        case .contribute: ContributeSheet(page: page, submit: submit)
        case .refundReceived: RefundReceivedSheet(page: page, submit: submit)
        case .refundFamilies: RefundFamiliesSheet(page: page, submit: submit)
        case .games: ExpenseGamesSheet(page: page, submit: submit)
        case .edit: EditExpenseSheet(page: page, submit: submit)
        }
    }

    // MARK: People, history, files

    private func people(_ page: ExpensePage) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: "Who shares it", count: page.people.count)
            if page.people.isEmpty {
                Text("Nobody yet.").font(.btSmall).foregroundStyle(Palette.muted).padding(.horizontal, 4)
            } else {
                Card {
                    VStack(spacing: 0) {
                        ForEach(Array(page.people.enumerated()), id: \.element.id) { index, person in
                            if index > 0 { Divider().padding(.leading, 16) }
                            NavigationLink(value: person.person) { ExpensePersonRow(person: person, refundable: page.refundable) }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("expensePerson-\(person.name)")
                        }
                    }
                }
            }
        }
    }

    private func history(_ page: ExpensePage) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: "History", count: nil)
            if page.history.isEmpty {
                Text("Nothing yet. Shares are billed when you send invoices.").font(.btSmall).foregroundStyle(Palette.muted).padding(.horizontal, 4)
            } else {
                Card {
                    VStack(spacing: 0) {
                        ForEach(Array(page.history.enumerated()), id: \.offset) { index, row in
                            if index > 0 { Divider().padding(.leading, 16) }
                            LedgerRow(
                                text: row.text, memo: row.memo, detail: [ShortDay.text(row.occurredOn), row.by].compactMap { $0 }.joined(separator: " · "),
                                amount: Money.signed(row.amountCents), reversed: row.reversed, receipt: nil, canUndo: row.canUndo, busy: busy == row.txnId
                            ) {} undo: {
                                undoing = row
                            }
                        }
                    }
                }
            }
        }
    }

    private func files(_ page: ExpensePage) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: "Receipts & invoices", count: page.files.count)
            Card {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(page.files) { file in
                        HStack(spacing: 12) {
                            if let url = URL(string: file.url) {
                                Link(destination: url) {
                                    Label(file.name, systemImage: file.isImage ? "photo" : "doc.text")
                                        .font(.btBody)
                                        .lineLimit(1)
                                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                }
                            }
                            Button { deletingFile = file } label: { Image(systemName: "trash") }
                                .foregroundStyle(Palette.danger)
                                .frame(minWidth: 44, minHeight: 44)
                                .accessibilityLabel("Delete \(file.name)")
                        }
                        .padding(.horizontal, 16)
                        Divider().padding(.leading, 16)
                    }
                    WebRowLink(path: page.webPath) {
                        Label(page.files.isEmpty ? "Keep the tournament's invoice or receipt here: add it on the web" : "Add a file on the web", systemImage: "arrow.up.right")
                            .font(.btLabel)
                            .foregroundStyle(Palette.primaryInk)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .padding(.horizontal, 16)
                    }
                }
            }
        }
    }

    // MARK: Loading and acting

    private func load() async {
        do {
            page = try await app.call { () async throws(APIFailure) in try await app.api.expense(team.id, route.id) }
            loadError = nil
        } catch {
            if page == nil { loadError = error.message }
        }
    }

    /// The page comes back with each action. Returns why it was refused, for a sheet to show.
    private func act(_ body: ExpenseBody, row: String) async -> String? {
        busy = row
        defer { busy = nil }
        do {
            let done = try await app.call { () async throws(APIFailure) in try await app.api.expenseAction(team.id, route.id, body) }
            page = done.page
            actionError = nil
            changed()
            return nil
        } catch {
            if sheet == nil { actionError = error.message }
            return error.message
        }
    }
}

enum ExpenseSheet: String, Identifiable {
    case settle, shares, payOut, contribute, refundReceived, refundFamilies, games, edit
    var id: String { rawValue }
}

/// Kind, refundable, how it's split, settled, due
private struct FlowChips: View {
    let page: ExpensePage

    var body: some View {
        FlowRow(spacing: 6) { chips }
    }

    @ViewBuilder private var chips: some View {
        Chip(text: page.categoryLabel)
        if page.refundable {
            Chip(text: page.refundableCents.map { "\(Money.format($0)) refundable" } ?? "Refundable", tone: .primary)
        }
        if let pricing = page.pricing { Chip(text: pricing) }
        if page.settled { Chip(text: "Settled", tone: .success) }
        if let due = page.dueDate { Text("Due \(ShortDay.text(due))").font(.btCaption).foregroundStyle(Palette.muted) }
    }
}

private struct ExpenseFigureCard: View {
    let figure: ExpenseFigure

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 4) {
                Text(figure.label).font(.btCaption).foregroundStyle(Palette.muted)
                Text(Money.format(figure.cents)).font(.btTitle).foregroundStyle(Palette.ink).minimumScaleFactor(0.7).lineLimit(1)
                Text(figure.sub).font(.btCaption).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 110, alignment: .topLeading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("expenseFigure-\(figure.id)")
    }
}

/// A person on an expense: their share, what's invoiced and paid, what's left
private struct ExpensePersonRow: View {
    let person: ExpensePerson
    let refundable: Bool

    private var line: String {
        var parts: [String] = []
        if let share = person.shareCents { parts.append("Share \(Money.format(share))") }
        parts.append("invoiced \(Money.format(person.invoicedCents))")
        if person.coveredCents > 0 { parts.append("covered \(Money.format(person.coveredCents))") }
        if refundable && person.refundedCents > 0 { parts.append("refunded \(Money.format(person.refundedCents))") }
        if person.paidCents > 0 { parts.append("paid \(Money.format(person.paidCents))") }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(person.name).font(.btBody).foregroundStyle(Palette.ink)
                    if let detail = person.detail { Text(detail).font(.btCaption).foregroundStyle(Palette.muted) }
                    if person.half { Chip(text: "Half") }
                }
                Text(line).font(.btCaption).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                if person.nextInvoiceCents != 0 {
                    Text("\(person.nextInvoiceCents > 0 ? "+" : "−")\(Money.format(abs(person.nextInvoiceCents))) on their next invoice")
                        .font(.btCaption).foregroundStyle(Palette.warning)
                }
            }
            Spacer(minLength: 8)
            if person.leftCents > 0 {
                Text(Money.format(person.leftCents)).font(.btBodyStrong).foregroundStyle(Palette.danger)
            } else if person.invoicedCents > 0 {
                Text("Paid").font(.btBodyStrong).foregroundStyle(Palette.success)
            } else {
                Text("–").font(.btBody).foregroundStyle(Palette.muted)
            }
            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Palette.subtle)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

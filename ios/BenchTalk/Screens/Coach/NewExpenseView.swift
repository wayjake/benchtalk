import SwiftUI

/// New expense (finances.expenses), as the web's: what it's for, its kind,
/// due date and details for families, refundable and how much, split a total
/// (full or half shares, rounded up to the dollar) or each person's own
/// amount, the games it's for, and who shares it.
struct NewExpenseView: View {
    let team: StaffTeam
    let created: (ExpenseCreated) -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var options: NewExpenseOptions?
    @State private var loadError: String?
    @State private var name = ""
    @State private var category = "tournament"
    @State private var hasDue = false
    @State private var due = Date.now
    @State private var details = ""
    @State private var refundable = false
    @State private var refundableAmount = ""
    @State private var mode = "split"
    @State private var total = ""
    @State private var roundUp = true
    @State private var gameIds: Set<String> = []
    @State private var rows: [SharePick] = []
    @State private var error: String?
    @State private var busy = false

    var body: some View {
        NavigationStack {
            Group {
                if let options {
                    form(options)
                } else if let loadError {
                    CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load the form", message: loadError) {
                        Button("Try again") { Task { await load() } }.buttonStyle(.btPrimary)
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(ScreenGround())
            .navigationTitle("New expense")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                KeyboardDone()
            }
        }
        .task { await load() }
        .interactiveDismissDisabled(!name.isEmpty || !total.isEmpty)
    }

    private var problem: String? {
        if name.trimmingCharacters(in: .whitespaces).isEmpty { return "Give it a name, like “Surf Cup hotel”." }
        if mode == "split" && AmountField.cents(total) == nil { return "Enter the total in dollars." }
        if refundable && !refundableAmount.isEmpty && AmountField.cents(refundableAmount) == nil { return "Enter how much can come back in dollars, or leave it empty." }
        return ShareEditor.problem(rows, mode: mode)
    }

    private func form(_ options: NewExpenseOptions) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(options.intro).font(.btSmall).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)

                aboutCard(options)
                sharingCard
                if !options.games.isEmpty {
                    GamesPicker(games: options.games, hint: options.gamesHint, picked: $gameIds)
                }

                VStack(alignment: .leading, spacing: 8) {
                    SectionHeading(title: "Who shares it", count: nil)
                    ShareEditor(rows: $rows, mode: mode, totalCents: AmountField.cents(total), roundUp: roundUp)
                }

            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 6) {
                if let error { ErrorBanner(message: error) }
                if let problem, !name.isEmpty {
                    Text(problem).font(.btCaption).foregroundStyle(Palette.muted)
                }
                Button { Task { await save() } } label: { BusyLabel(title: "Add expense", busy: busy) }
                    .buttonStyle(.btPrimary)
                    .disabled(problem != nil || busy)
                    .accessibilityIdentifier("addExpense")
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(.bar)
        }
    }

    private func aboutCard(_ options: NewExpenseOptions) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 16) {
                NoteField(label: "What it's for", placeholder: "Surf Cup hotel", text: $name, identifier: "expenseName")
                CategoryPicker(categories: options.categories, category: $category)
                Toggle("Due date", isOn: $hasDue.animation()).font(.btLabel).accessibilityIdentifier("hasDue")
                if hasDue {
                    DatePicker("Due", selection: $due, displayedComponents: .date).font(.btLabel)
                }
                NoteField(label: options.detailsLabel + " (optional)", placeholder: "Entry fee plus the $400 referee deposit", text: $details, identifier: "expenseDetails")
                RefundableFields(refundable: $refundable, amount: $refundableAmount)
            }
            .padding(16)
        }
    }

    private var sharingCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 16) {
                Text("How it's shared").font(.btTitle).foregroundStyle(Palette.ink)
                Picker("How it's shared", selection: $mode) {
                    Text("Split a total").tag("split")
                    Text("Each their own").tag("fixed")
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("shareMode")
                Text(mode == "split"
                     ? "A full or half share each. People added later pay the same share."
                     : "Like a merch order, where everyone owes something different.")
                    .font(.btCaption).foregroundStyle(Palette.muted)
                if mode == "split" {
                    AmountField(label: "Total", amount: $total, identifier: "expenseTotal")
                    VStack(alignment: .leading, spacing: 2) {
                        Toggle("Round shares up to the dollar", isOn: $roundUp).font(.btLabel).accessibilityIdentifier("roundUp")
                        Text("$116 instead of $115.79. The few extra dollars come back when you settle up.")
                            .font(.btCaption).foregroundStyle(Palette.muted)
                    }
                }
            }
            .padding(16)
        }
    }

    private func load() async {
        do {
            let loaded = try await app.call { () async throws(APIFailure) in try await app.api.newExpenseOptions(team.id) }
            options = loaded
            category = loaded.defaultCategory
            rows = loaded.members.map(SharePick.init)
            due = APIDate.day(loaded.today) ?? .now
            loadError = nil
        } catch {
            loadError = error.message
        }
    }

    private func save() async {
        busy = true
        defer { busy = false }
        var body = ExpenseBody(ShareEditor.fields(rows, mode: mode))
        body.text("name", name)
        body["category"] = .text(category)
        body.text("details", details)
        body["dueDate"] = hasDue ? .text(ShortDay.iso(due)) : nil
        body["refundable"] = .flag(refundable)
        if refundable { body.text("refundableCents", refundableAmount.isEmpty ? nil : AmountField.typed(refundableAmount)) }
        body["mode"] = .text(mode)
        if mode == "split" {
            body["total"] = .text(AmountField.typed(total))
            body["rounding"] = .text(roundUp ? "dollar" : "cent")
        }
        body["gameId"] = .list(Array(gameIds))
        do {
            let made = try await app.call { () async throws(APIFailure) in try await app.api.createExpense(team.id, body) }
            created(made)
            dismiss()
        } catch {
            self.error = error.message
        }
    }
}

// MARK: Pieces shared with the expense's page

/// Ref fees, tournament fees, lodging & travel, uniform, other
struct CategoryPicker: View {
    let categories: [ExpenseOption]
    @Binding var category: String

    var body: some View {
        HStack {
            Text("Kind").font(.btLabel).foregroundStyle(Palette.ink)
            Spacer()
            Picker("Kind", selection: $category) {
                ForEach(categories) { option in Text(option.label).tag(option.id) }
            }
            .accessibilityIdentifier("expenseKind")
        }
    }
}

/// "Refundable", and how much of it can come back (empty: all of it)
struct RefundableFields: View {
    @Binding var refundable: Bool
    @Binding var amount: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Toggle("Refundable", isOn: $refundable.animation()).font(.btLabel).accessibilityIdentifier("refundable")
                Text("Some or all of it can come back, like a referee deposit.").font(.btCaption).foregroundStyle(Palette.muted)
            }
            if refundable {
                AmountField(label: "How much can come back (empty: all of it)", amount: $amount, identifier: "refundableAmount")
            }
        }
    }
}

/// The games an expense is for, ticked
struct GamesPicker: View {
    let games: [ExpenseGame]
    let hint: String
    @Binding var picked: Set<String>
    @State private var open = false

    var body: some View {
        Card {
            DisclosureGroup(isExpanded: $open) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(hint).font(.btCaption).foregroundStyle(Palette.muted).padding(.vertical, 8)
                    ForEach(games) { game in
                        Button {
                            if picked.contains(game.id) { picked.remove(game.id) } else { picked.insert(game.id) }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: picked.contains(game.id) ? "checkmark.square.fill" : "square")
                                    .font(.title3)
                                    .foregroundStyle(picked.contains(game.id) ? Palette.primary : Palette.field)
                                Text(game.label).font(.btBody).foregroundStyle(Palette.ink)
                                Spacer(minLength: 0)
                            }
                            .frame(minHeight: 44)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(picked.contains(game.id) ? .isSelected : [])
                    }
                }
            } label: {
                HStack {
                    Text("Games it's for").font(.btLabel).foregroundStyle(Palette.ink)
                    if !picked.isEmpty { Chip(text: "\(picked.count)") }
                }
            }
            .padding(16)
            .accessibilityIdentifier("expenseGames")
        }
    }
}

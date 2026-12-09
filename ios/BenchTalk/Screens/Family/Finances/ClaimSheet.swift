import SwiftUI

/// "I sent a payment": how much, how, and a note for the coach. Nothing is
/// recorded until the coach confirms it arrived.
struct ClaimSheet: View {
    let team: TeamMoney
    let methods: [PaymentMethodOption]
    let model: FinancesModel
    @Environment(\.dismiss) private var dismiss
    @State private var amount: String
    @State private var method: String
    @State private var note = ""
    @State private var sending = false
    @State private var error: String?
    /// Made once per form, so a retry makes one claim
    @State private var clientKey = "ios-\(UUID().uuidString)"

    init(team: TeamMoney, methods: [PaymentMethodOption], model: FinancesModel) {
        self.team = team
        self.methods = methods
        self.model = model
        _amount = State(initialValue: team.claim.map { Money.plain($0.suggestedCents) } ?? "")
        _method = State(initialValue: team.claim?.method ?? methods.first?.id ?? "venmo")
    }

    private var cents: Int? { Money.parse(amount).flatMap { $0 > 0 ? $0 : nil } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Tell the coach what you sent. They confirm it once it's in their account.")
                        .font(.btSmall).foregroundStyle(Palette.muted)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("How much you sent").font(.btLabel).foregroundStyle(Palette.ink)
                        HStack(spacing: 4) {
                            Text("$").font(.btBody).foregroundStyle(Palette.muted)
                            TextField("85.00", text: $amount)
                                .keyboardType(.decimalPad)
                                .font(.btBody)
                                .accessibilityIdentifier("claimAmount")
                                .accessibilityLabel("How much you sent")
                        }
                        .fieldFrame()
                        if !amount.isEmpty && cents == nil {
                            Text("Enter dollars, like 85 or 85.50").font(.btCaption).foregroundStyle(Palette.danger)
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("How you sent it").font(.btLabel).foregroundStyle(Palette.ink)
                        // All six in view: one tap, nothing hidden in a menu
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 8) {
                            ForEach(methods) { option in
                                let picked = option.id == method
                                Button {
                                    method = option.id
                                } label: {
                                    Text(option.label)
                                        .font(.btLabel)
                                        .foregroundStyle(picked ? Palette.onPrimary : Palette.ink)
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                        .background(picked ? Palette.primary : Palette.surface, in: .rect(cornerRadius: 12))
                                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(picked ? Palette.primary : Palette.field, lineWidth: 1))
                                        .contentShape(.rect)
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(picked ? .isSelected : [])
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Anything the coach should know").font(.btLabel).foregroundStyle(Palette.ink)
                        TextField("Sent from my partner's account", text: $note, axis: .vertical)
                            .font(.btBody)
                            .lineLimit(1...4)
                            .fieldFrame()
                            .accessibilityIdentifier("claimNote")
                            .onChange(of: note) { _, new in if new.count > 300 { note = String(new.prefix(300)) } }
                    }

                    if let error { ErrorBanner(message: error) }

                    Button {
                        Task { await send() }
                    } label: {
                        BusyLabel(title: "Tell the coach", busy: sending)
                    }
                    .buttonStyle(.btPrimary)
                    .disabled(cents == nil || sending)
                    .accessibilityIdentifier("tellCoach")
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(ScreenGround())
            .navigationTitle("I sent a payment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .presentationDetents([.large])
    }

    private func send() async {
        guard cents != nil else { return }
        sending = true
        defer { sending = false }
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        error = await model.sendClaim(ClaimBody(teamId: team.teamId, amount: amount, method: method, note: trimmed.isEmpty ? nil : trimmed, clientKey: clientKey))
        if error == nil { dismiss() }
    }
}

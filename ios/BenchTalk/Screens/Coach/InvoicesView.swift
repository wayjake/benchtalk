import SwiftUI

/// Where Finances goes for the Invoices screen
struct InvoicesRoute: Hashable {}

/// The Invoices screen (finances.invoices), as the web's page: what's ready
/// to send for each family (pick who gets it, then Send, asked first), the
/// invoice and receipt emails, and every sent invoice with its lines and the
/// family's pay link.
struct InvoicesView: View {
    let team: StaffTeam
    /// Finances reloads when something was sent
    let changed: () -> Void
    @Environment(AppModel.self) private var app
    @State private var page: InvoicesPage?
    @State private var loadError: String?
    @State private var actionError: String?
    @State private var banner: String?
    @State private var picked: Set<String> = []
    /// One per set of drafts, so a second tap never sends twice
    @State private var sendKey = UUID().uuidString
    @State private var sending = false
    @State private var confirmingSend = false
    @State private var opened: Set<String> = []
    @State private var copied: String?

    var body: some View {
        Group {
            if let page {
                content(page)
            } else if let loadError {
                CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load Invoices", message: loadError) {
                    Button("Try again") { Task { await load() } }.buttonStyle(.btPrimary)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(ScreenGround())
        .navigationTitle("Invoices")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
        .navigationDestination(for: TeamEmail.self) { email in
            if let page {
                InvoiceEmailView(team: team, email: email, editor: email == .invoice ? page.invoiceEmail : page.receiptEmail) { saved in
                    self.page = saved
                }
            }
        }
        .confirmationDialog(sendQuestion, isPresented: $confirmingSend, titleVisibility: .visible) {
            Button(chosen.count == 1 ? "Send it" : "Send them") { Task { await send() } }
                .accessibilityIdentifier("confirmSend")
            Button("Not yet", role: .cancel) {}
        } message: {
            Text(page?.sendNote ?? "")
        }
    }

    private var chosen: [InvoiceDraft] { (page?.drafts ?? []).filter { picked.contains($0.key) } }
    private var chosenCents: Int { chosen.reduce(0) { $0 + $1.totalCents } }
    private var sendQuestion: String {
        chosen.count == 1 ? "Send \(chosen[0].name)'s invoice for \(Money.format(chosenCents))?" : "Send \(chosen.count) invoices for \(Money.format(chosenCents))?"
    }

    private func content(_ page: InvoicesPage) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text(page.intro)
                    .font(.btSmall)
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
                if let actionError { ErrorBanner(message: actionError) }
                if let banner { BannerText(text: banner, warn: false) }
                ready(page)
                emails(page)
                sent(page)
            }
            .padding(16)
        }
        .safeAreaInset(edge: .bottom) {
            if !page.drafts.isEmpty { sendBar }
        }
    }

    // MARK: Ready to send

    private func ready(_ page: InvoicesPage) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionHeading(title: "Ready to send", count: page.drafts.count)
                Spacer()
                if page.drafts.count > 1 {
                    let all = picked.count == page.drafts.count
                    Button(all ? "Pick none" : "Pick all") { picked = all ? [] : Set(page.drafts.map(\.key)) }
                        .font(.btLabel)
                        .accessibilityIdentifier("pickAllInvoices")
                }
            }
            if page.drafts.isEmpty {
                Card {
                    VStack(spacing: 6) {
                        Image(systemName: "doc.text").font(.title2).foregroundStyle(Palette.subtle)
                        Text("Nothing to invoice").font(.btBodyStrong).foregroundStyle(Palette.ink)
                        Text(page.emptyText).font(.btSmall).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity)
                }
            } else {
                ForEach(page.drafts) { draft in
                    DraftCard(draft: draft, picked: picked.contains(draft.key)) {
                        if picked.contains(draft.key) { picked.remove(draft.key) } else { picked.insert(draft.key) }
                    }
                }
            }
        }
    }

    private var sendBar: some View {
        VStack(spacing: 8) {
            Text(chosen.isEmpty ? "No one picked" : "\(chosen.count) \(chosen.count == 1 ? "invoice" : "invoices") · \(Money.format(chosenCents))")
                .font(.btLabel)
                .foregroundStyle(Palette.muted)
            Button { confirmingSend = true } label: {
                BusyLabel(title: chosen.count == 1 ? "Send it" : "Send \(chosen.count)", busy: sending)
            }
            .buttonStyle(.btPrimary)
            .disabled(chosen.isEmpty || sending)
            .accessibilityIdentifier("sendInvoices")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.bar)
    }

    // MARK: The emails

    private func emails(_ page: InvoicesPage) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: "Emails", count: nil)
            Card {
                VStack(spacing: 0) {
                    emailRow(.invoice, subject: page.invoiceEmail.subject)
                    Divider().padding(.leading, 16)
                    emailRow(.receipt, subject: page.receiptEmail.subject)
                }
            }
        }
    }

    private func emailRow(_ email: TeamEmail, subject: String) -> some View {
        NavigationLink(value: email) {
            HStack(spacing: 12) {
                Image(systemName: email == .invoice ? "envelope" : "checkmark.seal").foregroundStyle(Palette.primary).frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(email.title).font(.btBodyStrong).foregroundStyle(Palette.ink)
                    Text(subject).font(.btCaption).foregroundStyle(Palette.muted).lineLimit(1)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Palette.subtle)
            }
            .padding(16)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("email-\(email.rawValue)")
    }

    // MARK: Sent

    private func sent(_ page: InvoicesPage) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: "Sent", count: page.sent.count)
            if page.sent.isEmpty {
                Text("No invoices sent yet.").font(.btSmall).foregroundStyle(Palette.muted).padding(.horizontal, 4)
            } else {
                Card {
                    VStack(spacing: 0) {
                        ForEach(Array(page.sent.enumerated()), id: \.element.id) { index, invoice in
                            if index > 0 { Divider().padding(.leading, 16) }
                            sentRow(invoice)
                        }
                    }
                }
            }
        }
    }

    private func sentRow(_ invoice: IssuedInvoice) -> some View {
        let open = opened.contains(invoice.id)
        return VStack(alignment: .leading, spacing: 10) {
            Button {
                if open { opened.remove(invoice.id) } else { opened.insert(invoice.id) }
            } label: {
                SentSummary(invoice: invoice, open: open)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("invoice-\(invoice.number)")
            if open {
                InvoiceLines(lines: invoice.lines, footnote: invoice.footnote)
                if let url = invoice.payUrl {
                    Button(copied == invoice.id ? "Copied" : "Copy pay link", systemImage: copied == invoice.id ? "checkmark" : "link") {
                        UIPasteboard.general.string = url
                        copied = invoice.id
                    }
                    .font(.btLabel)
                    .accessibilityIdentifier("copyPayLink-\(invoice.number)")
                }
            }
        }
        .padding(16)
    }

    // MARK: Loading and sending

    private func load() async {
        do {
            let loaded = try await app.call { () async throws(APIFailure) in try await app.api.invoices(team.id) }
            show(loaded)
            loadError = nil
        } catch {
            if page == nil { loadError = error.message }
        }
    }

    /// Every draft starts picked; a new set of drafts (after a send) starts over
    private func show(_ loaded: InvoicesPage) {
        if loaded.drafts.map(\.key) != page?.drafts.map(\.key) {
            picked = Set(loaded.drafts.map(\.key))
        }
        page = loaded
    }

    private func send() async {
        let families = chosen.map(\.key)
        let count = families.count
        sending = true
        defer { sending = false }
        do {
            let done = try await app.call { () async throws(APIFailure) in try await app.api.invoicesAction(team.id, .send(families, key: sendKey)) }
            sendKey = UUID().uuidString
            show(done.page)
            actionError = nil
            banner = count == 1 ? "Sent 1 invoice." : "Sent \(count) invoices."
            changed()
        } catch {
            actionError = error.message
            banner = nil
        }
    }
}

// MARK: Pieces

/// One family's invoice before it's sent: tap to pick it or not
private struct DraftCard: View {
    let draft: InvoiceDraft
    let picked: Bool
    let toggle: () -> Void

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Button(action: toggle) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Image(systemName: picked ? "checkmark.square.fill" : "square")
                            .font(.title3)
                            .foregroundStyle(picked ? Palette.primary : Palette.subtle)
                        Text(draft.name).font(.btBodyStrong).foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
                        Spacer(minLength: 8)
                        Text(Money.format(draft.totalCents)).font(.btBodyStrong).foregroundStyle(Palette.ink)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(draft.name), \(Money.format(draft.totalCents))")
                .accessibilityValue(picked ? "Picked" : "Not picked")
                .accessibilityIdentifier("draft-\(draft.name)")
                InvoiceLines(lines: draft.lines, footnote: draft.footnote).padding(.leading, 36)
                Label(draft.to, systemImage: draft.noEmail ? "exclamationmark.circle.fill" : draft.emailed ? "envelope" : "iphone")
                    .font(.btCaption)
                    .foregroundStyle(draft.noEmail ? Palette.warning : Palette.muted)
                    .padding(.leading, 36)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// A sent invoice's row: number, who, when, what's left and the total
private struct SentSummary: View {
    let invoice: IssuedInvoice
    let open: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("#\(invoice.number)").font(.btLabel).foregroundStyle(Palette.muted).monospacedDigit()
            VStack(alignment: .leading, spacing: 4) {
                Text(invoice.name).font(.btBody).foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
                HStack(spacing: 6) {
                    Text(ShortDay.text(invoice.issuedOn)).font(.btCaption).foregroundStyle(Palette.muted)
                    Chip(text: invoice.status.prefix(1).uppercased() + invoice.status.dropFirst(), tone: tone)
                }
            }
            Spacer(minLength: 8)
            Text(Money.format(invoice.totalCents)).font(.btBodyStrong).foregroundStyle(Palette.ink)
            Image(systemName: open ? "chevron.up" : "chevron.down").font(.footnote).foregroundStyle(Palette.subtle)
        }
        .contentShape(.rect)
    }

    private var tone: Chip.Tone {
        switch invoice.tone {
        case "success": .success
        case "warning": .warning
        default: .neutral
        }
    }
}

/// An invoice's lines, with what could come back and the footnote that explains it
struct InvoiceLines: View {
    let lines: [DraftLine]
    let footnote: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(line.label).font(.btSmall).foregroundStyle(Palette.muted)
                        if let refundable = line.refundable {
                            Text(refundable).font(.btCaption).foregroundStyle(Palette.subtle)
                        }
                    }
                    Spacer(minLength: 8)
                    Text(Money.signed(line.cents)).font(.btSmall).foregroundStyle(Palette.muted).monospacedDigit()
                }
            }
            if let footnote {
                Text(footnote).font(.btCaption).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

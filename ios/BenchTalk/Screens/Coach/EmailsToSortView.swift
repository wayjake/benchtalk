import SwiftUI

/// Emails that came in for no clear family, as the web's "Emails to sort"
/// card (messages.email-sorting): pick the family and Move puts it in your own
/// private thread with them, which opens; Ignore leaves it out for good.
struct EmailsToSortView: View {
    let teamId: String
    @Binding var path: [MessagesRoute]
    @Environment(AppModel.self) private var app
    @State private var list: EmailsToSort?
    @State private var loadError: String?
    @State private var picked: [String: EmailsToSort.Family] = [:]
    @State private var working: String?
    @State private var errors: [String: String] = [:]

    var body: some View {
        Group {
            if let list {
                content(list)
            } else if let loadError {
                CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load the emails", message: loadError) {
                    Button("Try again") { Task { await load() } }.buttonStyle(.btPrimary)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(ScreenGround())
        .navigationTitle("Emails to sort")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func content(_ list: EmailsToSort) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(list.words.intro)
                    .font(.btSmall)
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                if list.emails.isEmpty {
                    Card {
                        Text(list.words.empty)
                            .font(.btSmall)
                            .foregroundStyle(Palette.muted)
                            .padding(20)
                    }
                    .accessibilityIdentifier("nothingToSort")
                }
                ForEach(list.emails) { email in
                    card(email, list: list)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .refreshable { await load() }
    }

    private func card(_ email: EmailsToSort.Email, list: EmailsToSort) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                heading(email)
                if !email.preview.isEmpty {
                    Text(email.preview)
                        .font(.btSmall)
                        .foregroundStyle(Palette.ink)
                        .lineLimit(6)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if list.families.isEmpty {
                    Text(list.words.noFamilies).font(.btSmall).foregroundStyle(Palette.muted)
                } else {
                    familyPicker(email, list: list)
                }
                if let error = errors[email.id] {
                    ErrorBanner(message: error)
                }
                HStack(spacing: 12) {
                    Button {
                        Task { await move(email) }
                    } label: {
                        BusyLabel(title: "Move", busy: working == email.id + ":move").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.btPrimary)
                    .disabled(picked[email.id] == nil || working != nil)
                    .accessibilityIdentifier("moveEmail")
                    Button {
                        Task { await ignore(email) }
                    } label: {
                        BusyLabel(title: "Ignore", busy: working == email.id + ":ignore").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.btRaised)
                    .disabled(working != nil)
                    .accessibilityIdentifier("ignoreEmail")
                }
            }
            .padding(20)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("emailToSort")
    }

    /// Who it's from and when, its address and subject, and why to be careful
    @ViewBuilder private func heading(_ email: EmailsToSort.Email) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(email.from).font(.btBodyStrong).foregroundStyle(Palette.ink).lineLimit(1)
                Spacer(minLength: 8)
                Text(MessageFormat.messageTime(email.receivedAt)).font(.btCaption).foregroundStyle(Palette.subtle)
            }
            Text([email.fromEmail, email.subject].compactMap { $0 }.joined(separator: " · "))
                .font(.btSmall)
                .foregroundStyle(Palette.muted)
                .lineLimit(2)
        }
        if !email.verified || email.autoReply {
            HStack(spacing: 6) {
                if !email.verified { Chip(text: "Sender not verified", tone: .warning, systemImage: "exclamationmark.shield") }
                if email.autoReply { Chip(text: "Auto-reply") }
            }
        }
    }

    private func familyPicker(_ email: EmailsToSort.Email, list: EmailsToSort) -> some View {
        Menu {
            ForEach(list.families, id: \.email) { family in
                Button(family.label) { picked[email.id] = family }
            }
        } label: {
            HStack {
                Text(picked[email.id]?.label ?? list.words.pick)
                    .foregroundStyle(picked[email.id] == nil ? Palette.muted : Palette.ink)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Image(systemName: "chevron.up.chevron.down").foregroundStyle(Palette.subtle)
            }
            .fieldFrame()
        }
        .accessibilityLabel(picked[email.id].map { "Move to \($0.label)" } ?? list.words.pick)
        .accessibilityIdentifier("pickFamily")
    }

    private func load() async {
        do {
            list = try await app.call { () async throws(APIFailure) -> EmailsToSort in
                try await app.api.emailsToSort(teamId)
            }
            loadError = nil
        } catch {
            if list == nil { loadError = error.message }
        }
    }

    private func move(_ email: EmailsToSort.Email) async {
        guard let family = picked[email.id] else { return }
        working = email.id + ":move"
        defer { working = nil }
        do {
            let sorted = try await app.call { () async throws(APIFailure) -> EmailSorted in
                try await app.api.sortEmail(teamId, email.id, .move(to: family.email))
            }
            done(email)
            if let id = sorted.conversationId { path.append(.conversation(id)) }
        } catch {
            fail(email, error)
        }
    }

    private func ignore(_ email: EmailsToSort.Email) async {
        working = email.id + ":ignore"
        defer { working = nil }
        do {
            _ = try await app.call { () async throws(APIFailure) -> EmailSorted in
                try await app.api.sortEmail(teamId, email.id, .ignore)
            }
            done(email)
        } catch {
            fail(email, error)
        }
    }

    private func done(_ email: EmailsToSort.Email) {
        withAnimation { list?.emails.removeAll { $0.id == email.id } }
        picked[email.id] = nil
        errors[email.id] = nil
    }

    /// Already sorted by someone else: it just goes; anything else shows on its card
    private func fail(_ email: EmailsToSort.Email, _ error: APIFailure) {
        if case .server(let server) = error, server.status == 404 {
            done(email)
        } else {
            errors[email.id] = error.message
        }
    }
}

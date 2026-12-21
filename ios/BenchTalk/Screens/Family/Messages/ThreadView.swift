import SwiftUI

/// One conversation, or the replies under one message. Messages oldest first,
/// newest at the bottom, with the box under them. While it's on screen it
/// reloads every few seconds and marks what's there read.
struct ThreadView: View {
    let conversationId: String
    let scope: ThreadModel.Scope
    @Binding var path: [MessagesRoute]
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @State private var model: ThreadModel?
    @State private var draft = ""
    @State private var askingTerms = false
    @State private var reporting: Message?
    @State private var reported: Message?
    @State private var deleting: Message?
    @State private var showingPeople = false
    @State private var notesFor: NotesTarget?
    /// Staff in a private thread: also email the message. Nil until touched,
    /// then it starts on when the family wouldn't see it on the app.
    @State private var emailIt: Bool?
    @FocusState private var composing: Bool

    /// How often an open thread looks for new messages (no realtime yet).
    private static let pollEvery: Duration = .seconds(8)

    var body: some View {
        Group {
            if let model {
                content(model)
            } else {
                Color.clear
            }
        }
        .background(Palette.canvas.ignoresSafeArea())
        .navigationTitle(scope == .conversation ? model?.header?.title ?? "" : "Thread")
        .navigationSubtitle(subtitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if scope == .conversation, model?.header?.isStaff == true {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { if await model?.markUnread() == true { close() } }
                    } label: {
                        Image(systemName: "envelope.badge")
                    }
                    .accessibilityLabel("Mark unread")
                    .accessibilityIdentifier("markUnread")
                }
            }
            if scope == .conversation, let header = model?.header, let family = header.family, app.isOn(.messagesEmailSorting) {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        notesFor = NotesTarget(teamId: header.teamId, family: family.email)
                    } label: {
                        Image(systemName: family.notes > 0 ? "note.text" : "note.text.badge.plus")
                    }
                    .accessibilityLabel(family.notes == 1 ? "Notes, 1" : "Notes, \(family.notes)")
                    .accessibilityIdentifier("familyNotes")
                }
            }
            if scope == .conversation, let kind = model?.header?.kind, kind == .group || kind == .channel {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingPeople = true
                    } label: {
                        Image(systemName: kind == .group ? "person.2" : "info.circle")
                    }
                    .accessibilityLabel(kind == .group ? "People in this group" : "About this channel")
                    .accessibilityIdentifier("conversationPeople")
                }
            }
        }
        .sheet(item: $notesFor, onDismiss: { Task { await model?.load() } }, content: { target in
            FamilyNotesSheet(teamId: target.teamId, family: target.family)
        })
        .sheet(isPresented: $showingPeople) {
            PeopleSheet(conversationId: conversationId) {
                Task { await model?.load() }
            } left: {
                close()
            }
        }
        .alert("You're not in this conversation anymore", isPresented: Binding(get: { model?.gone == true }, set: { _ in })) {
            Button("OK") { close() }
        } message: {
            Text("You left it, or someone took you out of it.")
        }
        .task {
            if model == nil { model = ThreadModel(app: app, conversationId: conversationId, scope: scope) }
            // Words another screen drafted for this thread (Tasks' Message), once
            if scope == .conversation, let words = app.threadDrafts.removeValue(forKey: conversationId) {
                draft = words
            }
            await model?.load()
        }
        .task(id: scenePhase) {
            // Look for new messages while the thread is on screen and the app is in front
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                await model?.markRead()
                try? await Task.sleep(for: Self.pollEvery)
                guard !Task.isCancelled else { return }
                await model?.load()
            }
        }
    }

    /// Back to the list
    private func close() {
        if !path.isEmpty { path.removeLast() }
    }

    private var subtitle: String {
        guard let header = model?.header else { return "" }
        return scope == .conversation ? header.subtitle : header.title
    }

    @ViewBuilder
    private func content(_ model: ThreadModel) -> some View {
        if model.header != nil {
            thread(model)
        } else if let error = model.loadError {
            CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load this conversation", message: error) {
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

    private func thread(_ model: ThreadModel) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 4) {
                if model.hasOlder {
                    Button {
                        Task { await model.loadOlder() }
                    } label: {
                        BusyLabel(title: "Show earlier messages", busy: model.loadingOlder)
                    }
                    .buttonStyle(.btQuiet)
                    .tint(Palette.primary)
                }
                if model.messages.isEmpty, model.outbox.isEmpty, let empty = model.header?.emptyText {
                    Text(empty)
                        .font(.btSmall)
                        .foregroundStyle(Palette.muted)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 40)
                        .padding(.horizontal, 24)
                }
                ForEach(Array(model.messages.enumerated()), id: \.element.id) { index, message in
                    MessageRow(
                        message: message,
                        showsName: Self.showsName(message, after: index > 0 ? model.messages[index - 1] : nil),
                        isRoot: model.rootId == message.id,
                        header: model.header,
                        busy: model.busy.contains(message.id),
                        receipt: MessageReceipt(message, in: model.receipts),
                        actions: actions(model)
                    )
                    if model.rootId == message.id {
                        Text(model.messages.count > 1 ? "Replies" : "No replies yet")
                            .font(.btLabel)
                            .foregroundStyle(Palette.muted)
                            .padding(.top, 12)
                            .padding(.horizontal, 4)
                    }
                }
                ForEach(model.outbox) { outgoing in
                    OutgoingRow(outgoing: outgoing, retry: { Task { await model.retry(outgoing) } }, discard: { model.discard(outgoing) })
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
        }
        .defaultScrollAnchor(.bottom)
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await model.load() }
        .safeAreaInset(edge: .bottom) { composer(model) }
        .alert("That didn't work", isPresented: Binding(get: { model.actionError != nil }, set: { if !$0 { model.actionError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.actionError ?? "")
        }
        .sheet(isPresented: $askingTerms) {
            TermsSheet { agreed in
                askingTerms = false
                if agreed { Task { await send(model) } }
            }
        }
        .confirmationDialog("Why are you reporting this?", isPresented: Binding(get: { reporting != nil }, set: { if !$0 { reporting = nil } }), titleVisibility: .visible, presenting: reporting) { message in
            ForEach(ReportReason.allCases) { reason in
                Button(reason.label) {
                    Task {
                        if await model.report(message, reason: reason) { reported = message }
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("The team's coaches and BenchTalk will see your report.")
        }
        .alert("Reported", isPresented: Binding(get: { reported != nil }, set: { if !$0 { reported = nil } }), presenting: reported) { message in
            if message.sender.id != nil {
                Button("Block \(message.sender.firstName)", role: .destructive) { Task { await model.block(message.sender) } }
                Button("Not now", role: .cancel) {}
            } else {
                Button("OK", role: .cancel) {}
            }
        } message: { message in
            Text(message.sender.id != nil
                 ? "Thanks for telling us. Block \(message.sender.firstName) too? You won't see their messages, and they won't be told."
                 : "Thanks for telling us.")
        }
        .confirmationDialog("Delete this message?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible, presenting: deleting) { message in
            Button("Delete", role: .destructive) { Task { await model.delete(message) } }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("It's taken out of the conversation. A notification already on their phone stays.")
        }
    }

    private func actions(_ model: ThreadModel) -> MessageRow.Actions {
        MessageRow.Actions(
            react: app.isOn(.messagesReactions) && model.header?.canReply == true ? { emoji, message in Task { await model.toggle(emoji, on: message) } } : nil,
            openThread: model.scope == .conversation ? { message in path.append(.replies(conversationId: conversationId, rootId: message.id)) } : nil,
            gotIt: app.isOn(.announcementsGotIt) ? { message in Task { await model.gotIt(message) } } : nil,
            report: app.isOn(.messagesReportBlock) ? { message in reporting = message } : nil,
            delete: { message in deleting = message },
            emailAgain: { message in Task { await model.emailAgain(message) } }
        )
    }

    // MARK: The box

    /// The Email switch shows for staff writing a new message in a private thread
    private func emailChoice(_ model: ThreadModel) -> ConversationHeader.Delivery? {
        guard model.rootId == nil, let delivery = model.header?.delivery, delivery.canEmail else { return nil }
        return delivery
    }

    private func emailOn(_ model: ThreadModel) -> Bool {
        guard let delivery = emailChoice(model) else { return false }
        return emailIt ?? !delivery.pushReady
    }

    @ViewBuilder
    private func composer(_ model: ThreadModel) -> some View {
        if model.canSend {
            VStack(alignment: .leading, spacing: 6) {
                if let delivery = emailChoice(model) {
                    Toggle(isOn: Binding(get: { emailOn(model) }, set: { emailIt = $0 })) {
                        Label {
                            // The web's "Send by email" and its hint
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Send by email to \(delivery.email ?? "")")
                                    .font(.btSmall)
                                    .foregroundStyle(Palette.ink)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Text(delivery.pushReady
                                     ? "They get a push either way. Turn this on to email it too."
                                     : "No app notifications on their side: without email they won't know until they open the app.")
                                    .font(.btCaption)
                                    .foregroundStyle(Palette.muted)
                            }
                        } icon: {
                            Image(systemName: "envelope").foregroundStyle(Palette.muted)
                        }
                    }
                    .toggleStyle(.switch)
                    .padding(.horizontal, 6)
                    .accessibilityIdentifier("emailToggle")
                }
                box(model)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.bar)
        } else if let note = model.cantSendNote {
            Text(note)
                .font(.btSmall)
                .foregroundStyle(Palette.muted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(16)
                .background(.bar)
        }
    }

    private func box(_ model: ThreadModel) -> some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField(model.rootId == nil ? model.header?.placeholder ?? "Message" : "Reply", text: $draft, axis: .vertical)
                .lineLimit(1...6)
                .focused($composing)
                .font(.btBody)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(minHeight: 44)
                .background(Palette.surface, in: .rect(cornerRadius: 22))
                .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(composing ? Palette.primary : Palette.field, lineWidth: composing ? 2 : 1) }
                .accessibilityIdentifier("composer")
            Button {
                if app.needsTerms { askingTerms = true } else { Task { await send(model) } }
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Palette.onPrimary)
                    .frame(width: 44, height: 44)
                    .background(Palette.primary, in: .circle)
            }
            .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .opacity(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.45 : 1)
            .accessibilityLabel("Send")
            .accessibilityIdentifier("sendMessage")
        }
    }

    private func send(_ model: ThreadModel) async {
        let text = draft
        draft = ""
        await model.send(text, email: emailOn(model))
    }

    /// A name over a message unless the one before is from the same person within five minutes.
    static func showsName(_ message: Message, after previous: Message?) -> Bool {
        guard !message.mine else { return false }
        guard let previous, previous.sender == message.sender, previous.announcement == nil, message.announcement == nil,
              let at = message.createdAt, let before = previous.createdAt else { return true }
        return at.timeIntervalSince(before) > 5 * 60
    }
}

/// A message sent from here that the server hasn't confirmed, or that didn't go out.
private struct OutgoingRow: View {
    let outgoing: ThreadModel.Outgoing
    let retry: () -> Void
    let discard: () -> Void

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            Text(outgoing.body)
                .font(.btBody)
                .foregroundStyle(Palette.onPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Palette.primary.opacity(outgoing.failed == nil ? 0.6 : 0.35), in: .rect(cornerRadius: 18))
            if let failed = outgoing.failed {
                Text(failed).font(.btCaption).foregroundStyle(Palette.danger).multilineTextAlignment(.trailing)
                HStack(spacing: 16) {
                    Button("Delete", action: discard).foregroundStyle(Palette.muted)
                    Button("Retry", action: retry).foregroundStyle(Palette.primary)
                }
                .font(.btLabel)
            } else {
                Text("Sending…").font(.btCaption).foregroundStyle(Palette.subtle)
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.leading, 48)
        .padding(.top, 6)
    }
}

/// Staff: whose notes the Notes sheet shows (messages.email-sorting)
private struct NotesTarget: Identifiable {
    let teamId: String
    let family: String
    var id: String { family }
}

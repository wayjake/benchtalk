import SwiftUI

/// One message: who sent it, the words, an announcement's Got it, a schedule
/// or task card, reactions, and its replies. Press and hold for reactions,
/// Reply in thread, Copy, Report and Delete. Your own messages show one tick
/// once sent and two once someone has read them; tapping a message shows who
/// read it and when, as on the web.
struct MessageRow: View {
    let message: Message
    let showsName: Bool
    /// The message a replies screen hangs under.
    let isRoot: Bool
    let header: ConversationHeader?
    let busy: Bool
    /// Who read it, where that's shown; nil on a replies screen
    var receipt: MessageReceipt?
    let actions: Actions
    @State private var showingReads = false

    /// What can be done to a message here; nil when it can't.
    struct Actions {
        var react: ((String, Message) -> Void)?
        var openThread: ((Message) -> Void)?
        var gotIt: ((Message) -> Void)?
        var report: ((Message) -> Void)?
        var delete: (Message) -> Void
        /// Staff: email your message again after its email didn't go out
        var emailAgain: ((Message) -> Void)?
    }

    var body: some View {
        VStack(alignment: message.mine ? .trailing : .leading, spacing: 4) {
            if showsName || isRoot {
                HStack(spacing: 6) {
                    Text(message.sender.name).font(.btLabel).foregroundStyle(Palette.ink)
                    if let role = message.sender.role?.label { Chip(text: role, tone: .primary) }
                }
                .padding(.horizontal, 4)
                .padding(.top, 8)
            }
            bubble
                .contextMenu { menu }
                .onTapGesture {
                    guard receipt != nil else { return }
                    withAnimation(.snappy) { showingReads.toggle() }
                }
                .accessibilityAction(named: receipt?.kind == .direct ? "When it was read" : "Who has seen it") {
                    showingReads.toggle()
                }
            if !message.reactions.isEmpty { reactions }
            if let thread = message.thread, thread.count >= 1, let open = actions.openThread {
                Button {
                    open(message)
                } label: {
                    Label(threadLabel(thread), systemImage: "arrowshape.turn.up.left.2")
                        .font(.btLabel)
                        .foregroundStyle(Palette.primary)
                        .frame(minHeight: 32)
                }
                .padding(.horizontal, 4)
            }
            if let at = message.createdAt {
                HStack(spacing: 4) {
                    Text(footer(at))
                    if let receipt, receipt.mine { Ticks(read: !receipt.readers.isEmpty) }
                }
                .font(.btCaption)
                .foregroundStyle(Palette.subtle)
                .padding(.horizontal, 4)
                .accessibilityElement(children: .combine)
            }
            if let error = message.email?.error, message.email?.sentTo == nil {
                EmailFailed(error: error) { actions.emailAgain?(message) }
            }
            if showingReads, let receipt {
                ReadInfo(receipt: receipt)
                    .transition(.opacity.combined(with: .scale(scale: 0.95, anchor: message.mine ? .topTrailing : .topLeading)))
            }
        }
        .frame(maxWidth: .infinity, alignment: message.mine ? .trailing : .leading)
        .padding(message.mine ? .leading : .trailing, 40)
        .opacity(busy ? 0.6 : 1)
    }

    // MARK: The bubble

    @ViewBuilder
    private var bubble: some View {
        if message.deleted {
            Text("Message deleted")
                .font(.btSmall.italic())
                .foregroundStyle(Palette.muted)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Palette.surface2, in: .rect(cornerRadius: 18))
        } else if let announcement = message.announcement {
            AnnouncementCard(message: message, announcement: announcement, gotIt: actions.gotIt, busy: busy)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                if !message.body.isEmpty {
                    Text(message.body)
                        .font(.btBody)
                        .foregroundStyle(message.mine ? Palette.onPrimary : Palette.ink)
                        .textSelection(.enabled)
                }
                if let notice = message.eventNotice { EventNoticeCard(notice: notice) }
                if let notice = message.taskNotice { TaskNoticeCard(notice: notice) }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .raised(message.mine ? Palette.primary : Palette.surface, in: .rect(cornerRadius: 18), level: message.mine ? 0 : 1)
        }
    }

    @ViewBuilder
    private var menu: some View {
        if !message.deleted {
            if let react = actions.react, let choices = header?.reactions, !choices.isEmpty {
                Section {
                    ForEach(choices, id: \.self) { emoji in
                        let mine = message.reactions.contains { $0.emoji == emoji && $0.mine }
                        Button(mine ? "\(emoji)  Take back" : emoji) { react(emoji, message) }
                    }
                }
            }
            if let open = actions.openThread, header?.canReply == true {
                Button { open(message) } label: { Label("Reply in thread", systemImage: "arrowshape.turn.up.left") }
            }
            Button {
                UIPasteboard.general.string = message.body
            } label: {
                Label("Copy", systemImage: "doc.on.doc")
            }
            if message.canReport, let report = actions.report {
                Button { report(message) } label: { Label("Report", systemImage: "flag") }
            }
            if message.canDelete {
                Button(role: .destructive) { actions.delete(message) } label: { Label("Delete", systemImage: "trash") }
            }
        }
    }

    // MARK: Under the bubble

    private var reactions: some View {
        HStack(spacing: 6) {
            ForEach(message.reactions, id: \.emoji) { reaction in
                Button {
                    actions.react?(reaction.emoji, message)
                } label: {
                    HStack(spacing: 4) {
                        Text(reaction.emoji)
                        Text("\(reaction.count)").font(.btCaption).foregroundStyle(reaction.mine ? Palette.primaryInk : Palette.muted)
                    }
                    .padding(.horizontal, 9)
                    .frame(minHeight: 30)
                    .background(reaction.mine ? Palette.primarySoft : Palette.surface, in: .capsule)
                    .overlay { Capsule().strokeBorder(reaction.mine ? Palette.primary.opacity(0.4) : Palette.line, lineWidth: 1) }
                }
                .buttonStyle(.plain)
                .disabled(actions.react == nil)
                .accessibilityLabel("\(reaction.emoji) \(reaction.count): \(ListFormatter.localizedString(byJoining: reaction.names))")
                .accessibilityHint(actions.react == nil ? "" : reaction.mine ? "Takes yours back" : "Adds yours")
            }
        }
        .padding(.horizontal, 2)
    }

    private func threadLabel(_ thread: Message.ThreadSummary) -> String {
        let replies = thread.count == 1 ? "1 reply" : "\(thread.count) replies"
        let names = thread.names.prefix(3).joined(separator: ", ")
        return names.isEmpty ? replies : "\(replies) · \(names)"
    }

    private func footer(_ at: Date) -> String {
        let time = MessageFormat.messageTime(at)
        if message.viaEmail { return "\(time) · by email" }
        // Your message's email copy went out too
        return message.email?.sentTo != nil ? "\(time) · emailed" : time
    }
}

/// An announcement: its subject over the text, and Got it until the family has answered.
private struct AnnouncementCard: View {
    let message: Message
    let announcement: Message.Announcement
    let gotIt: ((Message) -> Void)?
    let busy: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Chip(text: "Announcement", tone: .primary, systemImage: "megaphone")
            Text(announcement.subject).font(.btTitle).foregroundStyle(Palette.ink)
            Text(bodyWithoutSubject).font(.btBody).foregroundStyle(Palette.ink).textSelection(.enabled)
            if announcement.ask == .ack {
                if announcement.acknowledged {
                    Chip(text: "You said Got it", tone: .success, systemImage: "checkmark")
                } else if let gotIt {
                    Button {
                        gotIt(message)
                    } label: {
                        BusyLabel(title: "Got it", busy: busy)
                    }
                    .buttonStyle(.btPrimary)
                    .disabled(busy)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) {
            UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 20).fill(Palette.primary).frame(width: 4)
        }
        .raised(Palette.surface, in: .rect(cornerRadius: 20))
    }

    /// The chat copy starts with the subject; it's already the card's title.
    private var bodyWithoutSubject: String {
        let body = message.body
        guard body.hasPrefix(announcement.subject) else { return body }
        return String(body.dropFirst(announcement.subject.count)).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// A schedule change: the event now, and what it was, crossed out.
private struct EventNoticeCard: View {
    let notice: EventNotice

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Chip(text: label, tone: tone)
                Text(name).font(.btBodyStrong).foregroundStyle(Palette.ink)
            }
            Text(line(notice.after))
                .font(.btSmall)
                .foregroundStyle(Palette.ink)
                .strikethrough(notice.kind == .cancelled)
            if notice.kind == .changed, let before = notice.before, line(before) != line(notice.after) {
                Text(line(before)).font(.btSmall).foregroundStyle(Palette.muted).strikethrough()
                    .accessibilityLabel("Was \(line(before))")
            }
            if let later = notice.laterInSeries, later > 0 {
                Text(later == 1 ? "And 1 later practice" : "And \(later) later practices").font(.btCaption).foregroundStyle(Palette.muted)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface2, in: .rect(cornerRadius: 14))
    }

    private var label: String {
        switch notice.kind {
        case .cancelled: "Cancelled"
        case .restored: "Back on"
        default: "Changed"
        }
    }

    private var tone: Chip.Tone {
        switch notice.kind {
        case .cancelled: .danger
        case .restored: .success
        default: .warning
        }
    }

    private var name: String {
        notice.eventType == .game ? notice.title ?? "Game" : "Practice"
    }

    private func line(_ snapshot: EventNotice.Snapshot) -> String {
        [ScheduleFormat.shortDate(snapshot.date), ScheduleFormat.timeRange(snapshot.start, snapshot.end), snapshot.location]
            .compactMap { $0?.isEmpty == false ? $0 : nil }
            .joined(separator: " · ")
    }
}

/// A task reminder: what's still to do.
private struct TaskNoticeCard: View {
    let notice: TaskNotice

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Chip(text: "To do", tone: .primary, systemImage: "checklist")
            ForEach(notice.items, id: \.taskId) { item in
                VStack(alignment: .leading, spacing: 0) {
                    Text(item.title).font(.btBodyStrong).foregroundStyle(Palette.ink)
                    let detail = [item.dueDate.map { "Due \(ScheduleFormat.shortDate($0))" }, item.kidNames.isEmpty ? nil : item.kidNames.joined(separator: ", ")]
                        .compactMap { $0 }.joined(separator: " · ")
                    if !detail.isEmpty { Text(detail).font(.btSmall).foregroundStyle(Palette.muted) }
                }
            }
            if notice.more > 0 {
                Text(notice.more == 1 ? "And 1 more" : "And \(notice.more) more").font(.btCaption).foregroundStyle(Palette.muted)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface2, in: .rect(cornerRadius: 14))
    }
}

// MARK: Read receipts

/// What one message says about who read it (ReadReceipts.applies).
struct MessageReceipt: Equatable {
    let kind: ReadReceipts.Kind
    let mine: Bool
    let readers: [ReadReceipts.MessageReader]

    init?(_ message: Message, in receipts: ReadReceipts?) {
        guard let receipts, receipts.applies(to: message) else { return nil }
        kind = receipts.kind
        mine = message.mine
        readers = receipts.readers(of: message.id, senderId: message.sender.id)
    }
}

/// One tick once sent, two (in the primary colour) once someone has read it.
private struct Ticks: View {
    let read: Bool

    var body: some View {
        HStack(spacing: -5) {
            Image(systemName: "checkmark")
            if read { Image(systemName: "checkmark") }
        }
        .font(.system(size: 10, weight: .bold))
        .foregroundStyle(read ? Palette.primary : Palette.subtle)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(read ? "Read" : "Sent")
    }
}

/// Under a tapped message: when the other person read it (a private thread),
/// or who has seen it and when (a group, channel or the team chat).
private struct ReadInfo: View {
    let receipt: MessageReceipt
    @State private var open: Bool

    init(receipt: MessageReceipt) {
        self.receipt = receipt
        _open = State(initialValue: receipt.readers.count <= 5)
    }

    var body: some View {
        if receipt.kind == .direct || receipt.readers.isEmpty {
            Label {
                Text(pillText)
            } icon: {
                Ticks(read: !receipt.readers.isEmpty)
            }
                .font(.btCaption)
                .foregroundStyle(Palette.muted)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .raised(Palette.surface, in: .capsule, level: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(pillText)
                .accessibilityIdentifier("readInfo")
        } else {
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    withAnimation(.snappy) { open.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Ticks(read: true).accessibilityHidden(true)
                        Text("Seen by \(receipt.readers.count)").font(.btLabel).foregroundStyle(Palette.muted)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.down")
                            .font(.btCaption)
                            .foregroundStyle(Palette.subtle)
                            .rotationEffect(.degrees(open ? 180 : 0))
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("readInfo")
                .accessibilityValue(open ? "Expanded" : "Collapsed")
                if open {
                    Divider()
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(receipt.readers) { reader in
                                HStack(alignment: .firstTextBaseline, spacing: 12) {
                                    Text(reader.name).font(.btSmall).foregroundStyle(Palette.ink).lineLimit(1)
                                    Spacer(minLength: 8)
                                    Text(reader.at.map { MessageFormat.readTime($0) } ?? "Read")
                                        .font(.btCaption).foregroundStyle(Palette.subtle)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .accessibilityElement(children: .combine)
                            }
                        }
                    }
                    .frame(maxHeight: 220)
                    .fixedSize(horizontal: false, vertical: receipt.readers.count <= 6)
                }
            }
            .frame(width: 260)
            .raised(Palette.surface, in: .rect(cornerRadius: 14), level: 1)
        }
    }

    private var pillText: String {
        guard let reader = receipt.readers.first else { return receipt.kind == .direct ? "Not read yet" : "Not seen yet" }
        return reader.at.map { "Read \(MessageFormat.readTime($0))" } ?? "Read"
    }
}

/// Your message went out, but its email copy didn't: why, and Try again.
private struct EmailFailed: View {
    let error: String
    let retry: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "envelope.badge.shield.half.filled").foregroundStyle(Palette.warning)
            Text("Email didn't go out: \(error)")
                .font(.btCaption)
                .foregroundStyle(Palette.muted)
            Button("Try again", action: retry)
                .font(.btCaption.weight(.semibold))
                .frame(minHeight: 44)
                .accessibilityIdentifier("emailAgain")
        }
        .padding(.horizontal, 4)
        .accessibilityElement(children: .contain)
    }
}

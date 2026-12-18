import Observation
import SwiftUI

// An announcement's tracker, as the web's: how many did what was asked, the
// filters, each family's row, and for the sender Remind and Send again. A row
// opens the family's card: what happened to the email, their reply, Mark done,
// their thread (yours, or the team chat's replies) and the coaches' notes on
// them (FamilyNotesView).

@Observable
final class TrackerModel {
    let teamId: String
    let id: String
    private(set) var tracker: AnnouncementTracker?
    private(set) var loadError: String?
    private(set) var working: Work?
    var filter: String?
    /// What the last Remind or Send again did, or why it didn't
    var notice: Notice?
    private let app: AppModel

    enum Work: Equatable { case remind, retry, done(String) }

    struct Notice: Equatable {
        let text: String
        let good: Bool
    }

    init(app: AppModel, teamId: String, id: String) {
        self.app = app
        self.teamId = teamId
        self.id = id
    }

    func load() async {
        do {
            let fresh = try await app.call { () async throws(APIFailure) in try await app.api.announcementTracker(teamId, id) }
            tracker = fresh
            if filter == nil || !fresh.filters.contains(where: { $0.value == filter }) { filter = fresh.defaultFilter }
            loadError = nil
        } catch {
            if tracker == nil { loadError = error.message }
        }
    }

    var shown: [AnnouncementTracker.Recipient] {
        guard let tracker else { return [] }
        return tracker.recipients.filter { $0.matches(filter ?? tracker.defaultFilter) }
    }

    func remind() async {
        guard let words = tracker?.words else { return }
        working = .remind
        defer { working = nil }
        do {
            let answer = try await app.call { () async throws(APIFailure) in try await app.api.remindAnnouncement(teamId, id) }
            notice = Notice(text: "Reminder sent to \(words.count(answer.reminded)).", good: answer.reminded > 0)
        } catch {
            notice = Notice(text: error.message, good: false)
        }
        await load()
    }

    func retry() async {
        guard let words = tracker?.words else { return }
        working = .retry
        defer { working = nil }
        do {
            let answer = try await app.call { () async throws(APIFailure) in try await app.api.retryAnnouncement(teamId, id) }
            let still = answer.stillFailed > 0 ? " \(answer.stillFailed) still didn't send. Try again in a minute." : ""
            notice = Notice(text: "Sent to \(words.count(answer.resent)).\(still)", good: answer.stillFailed == 0)
        } catch {
            notice = Notice(text: error.message, good: false)
        }
        await load()
    }

    /// Mark done (or not) in your private thread with this family
    func setDone(_ recipient: AnnouncementTracker.Recipient, done: Bool) async -> String? {
        guard let conversationId = recipient.conversationId else { return nil }
        working = .done(recipient.id)
        defer { working = nil }
        do {
            try await app.call { () async throws(APIFailure) in try await app.api.markDone(conversationId, done: done) }
            await load()
            return nil
        } catch {
            return error.message
        }
    }
}

struct AnnouncementTrackerView: View {
    let teamId: String
    let id: String
    @Binding var path: [MessagesRoute]
    @Environment(AppModel.self) private var app
    @State private var model: TrackerModel?
    @State private var opened: AnnouncementTracker.Recipient?
    @State private var confirmingRemind = false
    @State private var confirmingRetry = false

    var body: some View {
        Group {
            if let model, let tracker = model.tracker {
                content(model, tracker)
            } else if let error = model?.loadError {
                CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load this announcement", message: error) {
                    Button("Try again") { Task { await model?.load() } }.buttonStyle(.btPrimary)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(ScreenGround())
        .navigationTitle("Announcement")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if model == nil { model = TrackerModel(app: app, teamId: teamId, id: id) }
            await model?.load()
        }
        .sheet(item: $opened) { recipient in
            if let model, let tracker = model.tracker {
                RecipientCard(recipient: tracker.recipients.first { $0.id == recipient.id } ?? recipient, tracker: tracker, model: model) { route in
                    opened = nil
                    path.append(route)
                }
            }
        }
    }

    private func content(_ model: TrackerModel, _ tracker: AnnouncementTracker) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(tracker.announcement.subject)
                        .font(.btTitle)
                        .foregroundStyle(Palette.ink)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("trackerSubject")
                    Text("Sent by \(tracker.senderName) · \(MessageFormat.messageTime(tracker.announcement.createdAt)) · \(tracker.familiesLabel)")
                        .font(.btSmall)
                        .foregroundStyle(Palette.muted)
                }
                .padding(.horizontal, 4)
                if let notice = model.notice {
                    Label(notice.text, systemImage: notice.good ? "checkmark.circle" : "exclamationmark.triangle")
                        .font(.btSmall)
                        .foregroundStyle(notice.good ? Palette.success : Palette.warning)
                        .padding(.horizontal, 4)
                        .accessibilityIdentifier("trackerNotice")
                }
                summary(tracker.summary)
                filters(model, tracker)
                rows(model, tracker)
                actions(model, tracker)
                if let note = tracker.othersNote {
                    Text(note).font(.btSmall).foregroundStyle(Palette.muted).padding(.horizontal, 4)
                }
                Card {
                    DisclosureGroup("What was sent") {
                        Text(tracker.announcement.body)
                            .font(.btSmall)
                            .foregroundStyle(Palette.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                            .padding(.top, 8)
                    }
                    .font(.btLabel)
                    .tint(Palette.ink)
                    .padding(16)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .refreshable { await model.load() }
    }

    private func summary(_ sum: AnnouncementTracker.Summary) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(sum.responded) of \(sum.total) \(sum.label)").font(.btBodyStrong).foregroundStyle(Palette.ink).monospacedDigit()
                    Spacer()
                    Text("\(sum.percent)%").font(.btSmall).foregroundStyle(Palette.muted).monospacedDigit()
                }
                ProgressView(value: Double(sum.percent), total: 100).tint(Palette.primary)
                    .accessibilityHidden(true)
                FlowStats(items: Self.stats(sum))
                if let note = sum.note {
                    Text(note).font(.btCaption).foregroundStyle(Palette.subtle)
                }
            }
            .padding(16)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("trackerSummary")
    }

    static func stats(_ sum: AnnouncementTracker.Summary) -> [(String, String, Bool)] {
        var items: [(String, String, Bool)] = [
            ("Delivered", "\(sum.delivered)", false),
            ("Opened", sum.opened.map(String.init) ?? "?", false),
            ("Replied", "\(sum.replied)", false),
        ]
        if let acknowledged = sum.acknowledged { items.append(("Got it", "\(acknowledged)", false)) }
        if sum.failed > 0 { items.append(("Didn't send", "\(sum.failed)", true)) }
        if sum.bounced > 0 { items.append(("Bounced", "\(sum.bounced)", true)) }
        return items
    }

    private func filters(_ model: TrackerModel, _ tracker: AnnouncementTracker) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(tracker.filters) { filter in
                    let chosen = (model.filter ?? tracker.defaultFilter) == filter.value
                    Button {
                        model.filter = filter.value
                    } label: {
                        HStack(spacing: 6) {
                            Text(filter.label)
                            Text("\(filter.count)").monospacedDigit().opacity(0.7)
                        }
                        .font(.btLabel)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .foregroundStyle(chosen ? Color.white : (filter.value == "needs" && filter.count >= 1 ? Palette.warning : Palette.ink))
                        .background(chosen ? Palette.ink : Palette.surface, in: .capsule)
                        .overlay(Capsule().stroke(chosen ? Color.clear : Palette.line, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                    .accessibilityIdentifier("filter-\(filter.value)")
                }
            }
            .padding(.horizontal, 4)
        }
    }

    private func rows(_ model: TrackerModel, _ tracker: AnnouncementTracker) -> some View {
        Card {
            let shown = model.shown
            if shown.isEmpty {
                Text(model.filter == "needs" ? "Nothing needs you right now." : "No \(tracker.words.families) here.")
                    .font(.btSmall)
                    .foregroundStyle(Palette.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 32)
            }
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, recipient in
                if index > 0 { Divider().overlay(Palette.line).padding(.leading, 40) }
                Button {
                    opened = recipient
                } label: {
                    RecipientRow(recipient: recipient, words: tracker.words)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("recipient")
            }
        }
    }

    @ViewBuilder
    private func actions(_ model: TrackerModel, _ tracker: AnnouncementTracker) -> some View {
        if let retry = tracker.retry {
            Button {
                confirmingRetry = true
            } label: {
                BusyLabel(title: retry.label, busy: model.working == .retry)
            }
            .buttonStyle(.btPrimary)
            .disabled(model.working != nil)
            .accessibilityIdentifier("retryAnnouncement")
            .alert("Send it again to \(tracker.words.count(retry.count))?", isPresented: $confirmingRetry) {
                Button("Cancel", role: .cancel) {}
                Button("Send") { Task { await model.retry() } }
            } message: {
                Text("Only those whose email didn't go out get it.")
            }
        }
        if let remind = tracker.remind {
            Button {
                confirmingRemind = true
            } label: {
                BusyLabel(title: remind.label, busy: model.working == .remind)
            }
            .buttonStyle(.btRaised)
            .disabled(model.working != nil)
            .accessibilityIdentifier("remindAnnouncement")
            .alert("Email a reminder to \(tracker.words.count(remind.count))?", isPresented: $confirmingRemind) {
                Button("Cancel", role: .cancel) {}
                Button("Remind") { Task { await model.remind() } }
            } message: {
                Text("Each gets the announcement again, marked as a reminder.")
            }
        }
    }
}

/// Labels and numbers that wrap onto as many lines as they need
private struct FlowStats: View {
    let items: [(String, String, Bool)]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { cells }
            VStack(alignment: .leading, spacing: 4) { cells }
        }
        .font(.btSmall)
    }

    private var cells: some View {
        ForEach(items, id: \.0) { label, value, bad in
            HStack(spacing: 4) {
                Text(label).foregroundStyle(bad ? Palette.danger : Palette.muted)
                Text(value).fontWeight(.semibold).foregroundStyle(bad ? Palette.danger : Palette.ink).monospacedDigit()
            }
        }
    }
}

struct RecipientRow: View {
    let recipient: AnnouncementTracker.Recipient
    let words: FamilyWords

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Circle()
                .fill(dot)
                .frame(width: 10, height: 10)
                .padding(.top, 6)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(recipient.label).font(.btBodyStrong).foregroundStyle(Palette.ink).lineLimit(1)
                    Spacer(minLength: 8)
                    Chip(text: recipient.badge.text, tone: Self.tone(recipient.badge.tone))
                }
                Text(Self.subtitle(recipient, words: words))
                    .font(.btSmall)
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
                if recipient.needsYouReason != nil, recipient.lastReply != nil, let reason = recipient.needsYouReason {
                    Text(reason).font(.btCaption).foregroundStyle(Palette.warning)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(.rect)
    }

    private var dot: Color {
        if recipient.needsYou { return Palette.warning }
        switch recipient.state {
        case "replied", "acknowledged": return Palette.success
        case "opened": return Palette.primary
        default: return Palette.line
        }
    }

    static func tone(_ name: String) -> Chip.Tone {
        switch name {
        case "danger": .danger
        case "success": .success
        case "primary": .primary
        case "warning": .warning
        default: .neutral
        }
    }

    /// The row's second line, in the web's order
    static func subtitle(_ row: AnnouncementTracker.Recipient, words: FamilyWords) -> String {
        if let reply = row.lastReply { return "“\(reply.split(whereSeparator: \.isWhitespace).joined(separator: " "))”" }
        if let reason = row.needsYouReason { return reason }
        if row.state == "bounced", let reason = row.bounceReason { return reason }
        if let when = row.acknowledgedAt { return "Got it from \(row.acknowledgedBy ?? "this \(words.family)") · \(MessageFormat.messageTime(when))" }
        if let when = row.sentAt {
            let reminded = row.remindedAt.map { " · reminded \(MessageFormat.messageTime($0))" } ?? ""
            return "Sent \(MessageFormat.messageTime(when))\(reminded)"
        }
        return row.error ?? "Sending…"
    }
}

/// One family's card: what happened to the email, their reply, Mark done, and
/// where to read the rest.
private struct RecipientCard: View {
    let recipient: AnnouncementTracker.Recipient
    let tracker: AnnouncementTracker
    let model: TrackerModel
    let open: (MessagesRoute) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var app
    @State private var error: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(recipient.email).font(.btSmall).foregroundStyle(Palette.muted).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Chip(text: recipient.badge.text, tone: RecipientRow.tone(recipient.badge.tone))
                        }
                        Text(reach).font(.btCaption).foregroundStyle(Palette.muted)
                        if let copy = recipient.testCopyTo {
                            Text("Test copy went to \(copy)").font(.btCaption).foregroundStyle(Palette.warning)
                        }
                    }
                }
                replySection
                if app.isOn(.messagesEmailSorting) {
                    Section {
                        NavigationLink {
                            FamilyNotesView(teamId: model.teamId, family: recipient.email)
                        } label: {
                            Label("Notes · coaches only", systemImage: "note.text")
                        }
                        .accessibilityIdentifier("recipientNotes")
                    }
                }
                Section("The email") {
                    ForEach(recipient.timeline, id: \.label) { step in
                        Label("\(step.label) \(MessageFormat.messageTime(step.time))", systemImage: step.problem ? "exclamationmark.triangle" : "checkmark")
                            .font(.btSmall)
                            .foregroundStyle(step.problem ? Palette.danger : Palette.ink)
                    }
                    if let reason = recipient.bounceReason {
                        Text("\(reason). Fix their email in Contacts, on the web.").font(.btSmall).foregroundStyle(Palette.danger)
                    }
                    if let failure = recipient.error {
                        Text(failure).font(.btSmall).foregroundStyle(Palette.danger)
                    }
                    if recipient.timeline.isEmpty && recipient.error == nil {
                        Text("Sending…").font(.btSmall).foregroundStyle(Palette.muted)
                    }
                }
                if let error {
                    Section { ErrorBanner(message: error).listRowInsets(EdgeInsets()) }
                }
            }
            .navigationTitle(recipient.label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var reach: String {
        recipient.pushReady ? "They'll get a notification" : recipient.onApp ? "On the app, notifications off" : "Not on the app yet"
    }

    @ViewBuilder
    private var replySection: some View {
        if recipient.inTeamChat {
            Section {
                Text(recipient.lastReply ?? "No reply from this \(tracker.words.family) yet.")
                    .font(.btSmall)
                    .foregroundStyle(recipient.lastReply == nil ? Palette.muted : Palette.ink)
                if let conversationId = recipient.conversationId, let messageId = recipient.messageId {
                    Button("Open the replies") { open(.replies(conversationId: conversationId, rootId: messageId)) }
                        .accessibilityIdentifier("openReplies")
                }
            } header: {
                Text("Their reply")
            } footer: {
                Text("This went to every \(tracker.words.family), so replies are in the team chat, under the announcement.")
            }
        } else if recipient.mine, let conversationId = recipient.conversationId {
            Section("Their reply") {
                if let reply = recipient.lastReply {
                    Text(reply).font(.btSmall).foregroundStyle(Palette.ink)
                }
                Button("Open your thread with them") { open(.conversation(conversationId)) }
                    .accessibilityIdentifier("openThread")
                Button {
                    Task { error = await model.setDone(recipient, done: recipient.needsReply) }
                } label: {
                    BusyLabel(title: recipient.needsReply ? "Mark done" : "Mark as needing a reply", busy: model.working == .done(recipient.id))
                }
                .disabled(model.working != nil)
                .accessibilityIdentifier("markDone")
            }
        } else {
            Section {
                Text("What this \(tracker.words.family) writes back goes to \(tracker.senderName)'s private messages with them, so only \(tracker.senderName) sees it.")
                    .font(.btSmall)
                    .foregroundStyle(Palette.muted)
            }
        }
    }
}

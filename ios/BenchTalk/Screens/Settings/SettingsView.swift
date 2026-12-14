import SwiftUI
import UIKit

/// The person's own settings, from the account menu: name, notifications,
/// calendar, blocked people, Delete account and Sign out. The same as the
/// web's Settings page; team settings come with the coach side.
struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var model: SettingsModel?

    var body: some View {
        NavigationStack {
            Group {
                if let model, let account = model.account {
                    SettingsContent(model: model, account: account)
                } else if let error = model?.loadError {
                    CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load your settings", message: error) {
                        Button("Try again") { Task { await model?.load() } }.buttonStyle(.btPrimary)
                    }
                } else {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(ScreenGround())
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .task {
            if model == nil { model = SettingsModel(app: app) }
            await model?.load()
        }
    }
}

private struct SettingsContent: View {
    @Environment(AppModel.self) private var app
    let model: SettingsModel
    let account: Account
    @State private var name = ""
    @State private var savedName = false
    @State private var copied = false
    @State private var confirmingReset = false
    @FocusState private var nameFocused: Bool

    private var nameChanged: Bool {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return !trimmed.isEmpty && trimmed != (account.name ?? "")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                if let error = model.actionError { ErrorBanner(message: error) }
                nameCard
                notificationsCard
                if app.isOn(.calendarFeed), let calendar = account.calendar { calendarCard(calendar) }
                ForEach(model.households) { household in
                    HouseholdCard(household: household, showTeam: model.households.count > 1, model: model)
                }
                moreCard
                Button {
                    Task { await app.signOut() }
                } label: {
                    Label("Sign out", systemImage: "rectangle.portrait.and.arrow.right")
                }
                .buttonStyle(.btRaised)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear { name = account.name ?? "" }
        .confirmationDialog("Make a new calendar link?", isPresented: $confirmingReset, titleVisibility: .visible) {
            Button("Make a new link", role: .destructive) { Task { await model.resetCalendar() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The old link stops working at once, so any calendar that uses it stops updating. Add your calendar again afterwards.")
        }
    }

    // MARK: Sections

    private var header: some View {
        HStack(spacing: 14) {
            InitialsTile(name: account.name ?? account.email, round: true)
            VStack(alignment: .leading, spacing: 2) {
                Text(account.name ?? "Your account").font(.btTitle).foregroundStyle(Palette.ink)
                Text("Signed in as \(account.email)").font(.btSmall).foregroundStyle(Palette.muted)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var nameCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text("Your name").font(.btBodyStrong).foregroundStyle(Palette.ink)
                Text("Coaches and families see it on your messages.").font(.btSmall).foregroundStyle(Palette.muted)
                TextField("Name", text: $name)
                    .textContentType(.name)
                    .submitLabel(.done)
                    .focused($nameFocused)
                    .fieldFrame(focused: nameFocused)
                    .accessibilityIdentifier("nameField")
                    .onSubmit { save() }
                    .onChange(of: name) { savedName = false }
                HStack {
                    if savedName {
                        Label("Saved", systemImage: "checkmark").font(.btLabel).foregroundStyle(Palette.success)
                    }
                    Spacer()
                    Button { save() } label: { BusyLabel(title: "Save", busy: model.savingName) }
                        .buttonStyle(.btPrimary)
                        .fixedSize()
                        .disabled(!nameChanged || model.savingName)
                        .accessibilityIdentifier("saveName")
                }
            }
            .padding(16)
        }
    }

    private func save() {
        guard nameChanged else { return }
        Task {
            if await model.saveName(name) {
                savedName = true
                nameFocused = false
                name = model.account?.name ?? name
            }
        }
    }

    private var notificationsCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Notifications").font(.btBodyStrong).foregroundStyle(Palette.ink)
                    Text(app.isOn(.accountPush)
                         ? "Your choices apply everywhere you use BenchTalk."
                         : "Your choices apply everywhere you use BenchTalk. Notifications on this phone come in a later update.")
                        .font(.btSmall).foregroundStyle(Palette.muted)
                }
                .padding(16)
                if app.isOn(.accountPush) {
                    Divider().padding(.leading, 16)
                    ThisPhoneRow()
                }
                ForEach(account.notifications) { setting in
                    Divider().padding(.leading, 16)
                    NotificationRow(setting: setting, model: model)
                }
            }
        }
    }

    private func calendarCard(_ calendar: CalendarLinks) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text("Your calendar").font(.btBodyStrong).foregroundStyle(Palette.ink)
                Text("Every game and practice on your teams, in your phone's calendar. Changes show up there by themselves.")
                    .font(.btSmall).foregroundStyle(Palette.muted)
                if let apple = calendar.apple {
                    Link(destination: apple) { Label("Add to Apple Calendar", systemImage: "calendar.badge.plus") }
                        .buttonStyle(.btPrimary)
                }
                if let google = calendar.google {
                    Link(destination: google) { Label("Add to Google Calendar", systemImage: "globe") }
                        .buttonStyle(.btRaised)
                }
                HStack {
                    Button {
                        UIPasteboard.general.url = calendar.https
                        copied = true
                    } label: {
                        Label(copied ? "Copied" : "Copy link", systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                    .buttonStyle(.btQuiet)
                    Spacer()
                    Button(model.resetting ? "Making a new link…" : "Reset link") { confirmingReset = true }
                        .buttonStyle(.btQuiet)
                        .disabled(model.resetting)
                }
                .font(.btLabel)
            }
            .padding(16)
        }
        .onChange(of: calendar) { copied = false }
    }

    private var moreCard: some View {
        Card {
            VStack(spacing: 0) {
                if app.isOn(.messagesReportBlock) {
                    NavigationLink { BlockedPeopleView(embedded: true) } label: {
                        SettingsLinkRow(title: "Blocked people", systemImage: "hand.raised.slash")
                    }
                }
                if app.isOn(.messagesReportBlock), app.isOn(.accountDelete) { Divider().padding(.leading, 52) }
                if app.isOn(.accountDelete) {
                    NavigationLink { DeleteAccountView() } label: {
                        SettingsLinkRow(title: "Delete account", systemImage: "trash", destructive: true)
                    }
                    .accessibilityIdentifier("deleteAccount")
                }
            }
        }
    }
}

/// Whether this phone gets notifications at all, separate from the
/// account-wide kinds below: turn them on, open iOS Settings if they were
/// turned off there, or send a test.
private struct ThisPhoneRow: View {
    @Environment(AppModel.self) private var app
    @State private var testing = false
    @State private var result: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: icon).frame(width: 22).foregroundStyle(tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text("This phone").font(.btBody).foregroundStyle(Palette.ink)
                    Text(status).font(.btSmall).foregroundStyle(Palette.muted)
                }
                Spacer()
            }
            .accessibilityElement(children: .combine)
            switch app.push.permission {
            case .notAsked:
                Button("Turn on notifications") { Task { await app.push.requestPermission() } }
                    .buttonStyle(.btPrimary)
                    .accessibilityIdentifier("turnOnNotifications")
            case .denied:
                Button("Open iOS Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .buttonStyle(.btRaised)
            case .allowed:
                Button {
                    Task { await test() }
                } label: {
                    BusyLabel(title: "Send a test notification", busy: testing)
                }
                .buttonStyle(.btRaised)
                .disabled(testing)
                .accessibilityIdentifier("testNotification")
                if let result {
                    Text(result).font(.btSmall).foregroundStyle(Palette.muted).accessibilityIdentifier("testNotificationResult")
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .task { await app.push.refresh() }
    }

    private var status: String {
        switch app.push.permission {
        case .allowed: "Notifications are on."
        case .notAsked: "Notifications are off."
        case .denied: "Turned off in iOS Settings → BenchTalk → Notifications."
        }
    }

    private var icon: String { app.push.permission == .allowed ? "bell.fill" : "bell.slash" }
    private var tint: Color { app.push.permission == .allowed ? Palette.success : Palette.muted }

    private func test() async {
        testing = true
        defer { testing = false }
        do {
            let answer = try await app.sendTestPush()
            result = answer.sent > 0
                ? "Sent. It shows in a few seconds, at the top of the screen."
                : "Apple didn't take it (\(answer.failed.first?.reason ?? "no reason given")). Try again later."
        } catch {
            result = error.message
        }
    }
}

/// One kind of notification: its switch, and its email switch when it can come by email.
private struct NotificationRow: View {
    let setting: NotificationSetting
    let model: SettingsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: binding(.push)) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(setting.label).font(.btBody).foregroundStyle(Palette.ink)
                        if setting.locked { Chip(text: "Always on") }
                    }
                    if let detail = setting.detail {
                        Text(detail).font(.btSmall).foregroundStyle(Palette.muted)
                    }
                }
            }
            .disabled(setting.locked || model.isPending(setting, .push))
            if setting.email != nil {
                Toggle(isOn: binding(.email)) {
                    Text("Also by email").font(.btSmall).foregroundStyle(Palette.ink)
                }
                .disabled(model.isPending(setting, .email))
                .accessibilityLabel("\(setting.label) by email")
            }
        }
        .tint(Palette.primary)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func binding(_ channel: NotificationChannel) -> Binding<Bool> {
        Binding(get: { model.value(setting, channel) }, set: { on in Task { await model.set(setting, channel, on: on) } })
    }
}

struct SettingsLinkRow: View {
    let title: String
    let systemImage: String
    var destructive = false

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: systemImage)
                .frame(width: 22)
                .foregroundStyle(destructive ? Palette.danger : Palette.primary)
            Text(title).font(.btBody).foregroundStyle(destructive ? Palette.danger : Palette.ink)
            Spacer()
            Image(systemName: "chevron.right").font(.btCaption).foregroundStyle(Palette.subtle)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .contentShape(.rect)
    }
}

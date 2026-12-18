import SwiftUI

/// The staff Families screen, as the web's (roster.families): each household
/// with a line per parent or guardian (on the app or not, their staff role,
/// their invite), Invite all, and the players no one can be invited for yet.
/// A household's name opens the family's page. On an adult team each player is
/// their own household, invited as themselves and edited on the Roster's form.
struct FamiliesView: View {
    let team: StaffTeam
    @Environment(AppModel.self) private var app
    @State private var families: TeamFamilies?
    @State private var loadError: String?
    /// What the last invite, role change or save did
    @State private var banner: String?
    @State private var actionError: String?
    @State private var inviting: String?
    @State private var confirmInviteAll = false
    @State private var household: HouseholdTarget?
    @State private var player: PlayerFormTarget?

    private var adult: Bool { team.kind == .adult }

    var body: some View {
        Group {
            if let families {
                content(families)
            } else if let loadError {
                CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load families", message: loadError) {
                    Button("Try again") { Task { await load() } }.buttonStyle(.btPrimary)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(ScreenGround())
        .navigationTitle(families?.words.title ?? (adult ? "Players" : "Families"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    if adult { player = PlayerFormTarget(playerId: nil) } else { household = HouseholdTarget(email: nil) }
                } label: {
                    Label(families?.words.add ?? "Add family", systemImage: "plus")
                }
                .accessibilityIdentifier("addFamily")
            }
        }
        .task { await load() }
        .refreshable { await load() }
        .sheet(item: $household) { target in
            HouseholdFormSheet(team: team, target: target) { saved in
                banner = saved?.message
                Task { await load() }
            }
        }
        .sheet(item: $player) { target in
            PlayerFormSheet(team: team, target: target) { _ in Task { await load() } }
        }
        .confirmationDialog(
            families?.inviteAll?.label ?? "Invite everyone?",
            isPresented: $confirmInviteAll,
            titleVisibility: .visible
        ) {
            Button(families?.inviteAll?.label ?? "Invite") { Task { await invite(.everyone, busyKey: "all") } }
                .accessibilityIdentifier("confirmInviteAll")
            Button("Not now", role: .cancel) {}
        } message: {
            Text("Everyone who hasn't had an invite yet, or whose link expired, gets one now.")
        }
    }

    private func content(_ families: TeamFamilies) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(families.words.summary)
                    .font(.btSmall)
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
                if let noEmail = families.words.noEmail {
                    Text(noEmail)
                        .font(.btSmall)
                        .foregroundStyle(Palette.warning)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 4)
                }
                if let actionError {
                    ErrorBanner(message: actionError)
                }
                if let banner {
                    Text(banner)
                        .font(.btSmall)
                        .foregroundStyle(Palette.success)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Palette.successSoft, in: .rect(cornerRadius: 14))
                        .accessibilityIdentifier("familiesBanner")
                }
                if let all = families.inviteAll {
                    Button {
                        confirmInviteAll = true
                    } label: {
                        HStack {
                            Label(all.label, systemImage: "paperplane")
                            if inviting == "all" { ProgressView() }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.btPrimary)
                    .disabled(inviting != nil)
                    .accessibilityIdentifier("inviteAll")
                }

                if families.households.isEmpty {
                    Card {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(families.words.emptyTitle).font(.btBodyStrong).foregroundStyle(Palette.ink)
                            Text(families.words.empty).font(.btSmall).foregroundStyle(Palette.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(20)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    ForEach(families.households) { household in
                        householdCard(household, families: families)
                    }
                }

                if !families.missing.isEmpty {
                    missingCard(families)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
    }

    private func householdCard(_ household: FamilyHousehold, families: TeamFamilies) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                NavigationLink {
                    FamilyDetailView(team: team, email: household.email) { Task { await load() } }
                } label: {
                    HStack(spacing: 8) {
                        Text(household.name)
                            .font(.btBodyStrong)
                            .foregroundStyle(Palette.ink)
                            .multilineTextAlignment(.leading)
                        if let guest = household.guestLabel {
                            Chip(text: guest, tone: .neutral)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Palette.subtle)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("household-\(household.name)")
                ForEach(household.parents) { parent in
                    Divider().overlay(Palette.line).padding(.leading, 16)
                    parentLine(parent)
                }
            }
        }
    }

    private func parentLine(_ parent: FamilyParent) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(parent.names).font(.btBody).foregroundStyle(Palette.ink)
                Text(parent.email).font(.btSmall).foregroundStyle(Palette.muted).lineLimit(1).truncationMode(.middle)
                HStack(spacing: 6) {
                    Chip(text: parent.badge.text, tone: Chip.Tone(named: parent.badge.tone))
                    if let role = parent.staffRole { Chip(text: role.label, tone: .primary) }
                    if let invite = parent.staffInvite { Chip(text: "\(invite.label) invite", tone: .primary) }
                }
                if let note = parent.note {
                    Group {
                        if let at = parent.invitedAt {
                            Text("\(note) Sent \(at.formatted(.relative(presentation: .named))).")
                        } else {
                            Text(note)
                        }
                    }
                    .font(.btCaption)
                    .foregroundStyle(parent.noteTone == "warning" ? Palette.warning : Palette.subtle)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)

            if parent.invite != nil || parent.inviteUrl != nil || parent.role != nil {
                FlowRow(spacing: 8) {
                    if let invite = parent.invite {
                        Button {
                            Task { await self.invite(.one(parent.email), busyKey: parent.email) }
                        } label: {
                            if inviting == parent.email { ProgressView() } else { Text(invite.label) }
                        }
                        .buttonStyle(PillButtonStyle(primary: invite.primary))
                        .disabled(inviting != nil)
                        .accessibilityIdentifier("invite-\(parent.email)")
                    }
                    if let url = parent.inviteUrl {
                        ShareLink(item: url) {
                            Label("Share link", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(PillButtonStyle())
                        .accessibilityIdentifier("shareInvite-\(parent.email)")
                    }
                    if let role = parent.role {
                        Menu {
                            Picker("Team role", selection: Binding(get: { role.current }, set: { picked in
                                Task { await setRole(parent, picked) }
                            })) {
                                ForEach(role.choices) { Text($0.label).tag($0.value) }
                            }
                        } label: {
                            Label("Team role: \(role.choices.first { $0.value == role.current }?.label ?? role.current)", systemImage: "person.badge.key")
                        }
                        .buttonStyle(PillButtonStyle())
                        .accessibilityIdentifier("role-\(parent.email)")
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func missingCard(_ families: TeamFamilies) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(families.words.missingTitle).font(.btBodyStrong).foregroundStyle(Palette.ink)
                    Text(families.words.missingHint).font(.btSmall).foregroundStyle(Palette.muted)
                }
                FlowRow(spacing: 8) {
                    ForEach(families.missing) { kid in
                        Button {
                            if adult { player = PlayerFormTarget(playerId: kid.id) } else { household = HouseholdTarget(email: nil, playerId: kid.id) }
                        } label: {
                            Label(kid.name, systemImage: "plus")
                        }
                        .buttonStyle(PillButtonStyle())
                        .accessibilityIdentifier("addFamilyFor-\(kid.name)")
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: Actions

    private func load() async {
        do {
            families = try await app.call { () async throws(APIFailure) in try await app.api.families(team.id) }
            loadError = nil
        } catch {
            if families == nil { loadError = error.message } else { actionError = error.message }
        }
    }

    private func invite(_ body: InviteBody, busyKey: String) async {
        inviting = busyKey
        defer { inviting = nil }
        actionError = nil
        do {
            // Emails families: never retried by itself
            let sent = try await app.call { () async throws(APIFailure) in try await app.api.inviteFamilies(team.id, body) }
            banner = sent.summary
            await load()
        } catch {
            actionError = error.message
        }
    }

    private func setRole(_ parent: FamilyParent, _ role: String) async {
        guard role != parent.role?.current else { return }
        actionError = nil
        do {
            let changed = try await app.call { () async throws(APIFailure) in
                try await app.api.setFamilyRole(team.id, RoleBody(email: parent.email, role: role))
            }
            banner = changed.message
            await load()
        } catch {
            actionError = error.message
        }
    }
}

/// One family's page, the web's family panel: who they are, how a message
/// reaches them, their answers for the next two weeks and recent
/// announcements, with Message, Invite, Edit and the coaches' notes.
struct FamilyDetailView: View {
    let team: StaffTeam
    /// Any parent's email in the household; follows the household if Edit changes it
    @State private var email: String
    /// Something changed (an invite, a save): the list reloads
    let changed: () -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var family: FamilyDetail?
    @State private var loadError: String?
    @State private var actionError: String?
    @State private var banner: String?
    @State private var working = false
    @State private var editing: HouseholdTarget?
    @State private var editingPlayer: PlayerFormTarget?

    init(team: StaffTeam, email: String, changed: @escaping () -> Void) {
        self.team = team
        _email = State(initialValue: email)
        self.changed = changed
    }

    var body: some View {
        Group {
            if let family {
                content(family)
            } else if let loadError {
                CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load the family", message: loadError) {
                    Button("Try again") { Task { await load() } }.buttonStyle(.btPrimary)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(ScreenGround())
        .navigationTitle(family?.label ?? "Family")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
        .sheet(item: $editing) { target in
            HouseholdFormSheet(team: team, target: target) { saved in
                // Removed: load() finds nothing and goes back to the list
                if let saved, !saved.emails.contains(email), let first = saved.emails.first { email = first }
                banner = saved?.message
                changed()
                Task { await load() }
            }
        }
        .sheet(item: $editingPlayer) { target in
            PlayerFormSheet(team: team, target: target) { _ in
                changed()
                Task { await load() }
            }
        }
    }

    private func content(_ family: FamilyDetail) -> some View {
        List {
            banners
            whoSection(family)
            actionsSection(family)
            upcomingSection(family)
            announcementsSection(family)
        }
        .scrollContentBackground(.hidden)
    }

    @ViewBuilder
    private var banners: some View {
        if let actionError {
            Section { ErrorBanner(message: actionError).listRowInsets(EdgeInsets()) }
        }
        if let banner {
            Section {
                Text(banner).font(.btSmall).foregroundStyle(Palette.success)
                    .accessibilityIdentifier("familyBanner")
            }
            .listRowBackground(Palette.successSoft)
        }
    }

    @ViewBuilder
    private func whoSection(_ family: FamilyDetail) -> some View {
        Section(family.words.family) {
            ForEach(family.players) { player in
                HStack {
                    Text(player.name).font(.btBodyStrong).foregroundStyle(Palette.ink)
                    Spacer()
                    if player.notLinked { Chip(text: "Not linked", tone: .warning) }
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                if let names = family.parentNames {
                    Text(names).font(.btBody).foregroundStyle(Palette.ink)
                }
                Text(family.email).font(.btSmall).foregroundStyle(Palette.muted)
                Chip(text: family.badge.text, tone: Chip.Tone(named: family.badge.tone))
                    .padding(.top, 4)
                Text(family.reach).font(.btCaption).foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("familySummary")
        }
        .listRowBackground(Palette.surface)
    }

    @ViewBuilder
    private func actionsSection(_ family: FamilyDetail) -> some View {
        Section {
            if app.isOn(.messagesStaff) {
                Button {
                    Task { await message(family) }
                } label: {
                    Label("Message", systemImage: "bubble.left")
                }
                .disabled(working)
                .accessibilityIdentifier("messageFamily")
            }
            if let invite = family.invite {
                Button {
                    Task { await sendInvite(family) }
                } label: {
                    Label(invite.label, systemImage: "paperplane")
                }
                .disabled(working)
                .accessibilityIdentifier("inviteFamily")
            }
            if let url = family.inviteUrl {
                ShareLink(item: url) { Label("Share invite link", systemImage: "square.and.arrow.up") }
            }
            Button {
                if team.kind == .adult, let first = family.players.first {
                    editingPlayer = PlayerFormTarget(playerId: first.id)
                } else {
                    editing = HouseholdTarget(email: family.email)
                }
            } label: {
                Label("Edit", systemImage: "pencil")
            }
            .accessibilityIdentifier("editFamily")
            NavigationLink {
                FamilyNotesView(teamId: team.id, family: family.notes.email)
            } label: {
                LabeledContent {
                    if family.notes.count >= 1 { Text("\(family.notes.count)") }
                } label: {
                    Label("Notes · coaches only", systemImage: "note.text")
                }
            }
            .accessibilityIdentifier("familyNotes")
        }
        .listRowBackground(Palette.surface)
    }

    @ViewBuilder
    private func upcomingSection(_ family: FamilyDetail) -> some View {
        Section(family.words.upcoming) {
            if family.upcoming.isEmpty {
                Text(family.words.noUpcoming).font(.btSmall).foregroundStyle(Palette.muted)
            }
            ForEach(family.upcoming) { event in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(event.title).font(.btBodyStrong).foregroundStyle(Palette.ink)
                        Spacer(minLength: 8)
                        Text(when(event)).font(.btCaption).foregroundStyle(Palette.muted)
                    }
                    FlowRow(spacing: 6) {
                        ForEach(event.answers, id: \.playerId) { answer in
                            Chip(text: answer.text, tone: Chip.Tone(named: answer.tone))
                        }
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .listRowBackground(Palette.surface)
    }

    @ViewBuilder
    private func announcementsSection(_ family: FamilyDetail) -> some View {
        Section("Announcements") {
            if family.announcements.isEmpty {
                Text(family.words.noAnnouncements).font(.btSmall).foregroundStyle(Palette.muted)
            }
            ForEach(family.announcements) { announcement in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(announcement.subject).font(.btBody).foregroundStyle(Palette.ink)
                        Text(announcement.createdAt.formatted(date: .abbreviated, time: .omitted))
                            .font(.btCaption).foregroundStyle(Palette.subtle)
                    }
                    Spacer(minLength: 8)
                    Chip(text: announcement.badge.text, tone: Chip.Tone(named: announcement.badge.tone))
                }
                .accessibilityElement(children: .combine)
            }
        }
        .listRowBackground(Palette.surface)
    }

    private func when(_ event: FamilyDetail.Upcoming) -> String {
        guard let day = FormDates.day(event.date) else { return event.date }
        let date = day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        guard let time = FormDates.time(event.time, on: day) else { return date }
        return "\(date) · \(time.formatted(date: .omitted, time: .shortened))"
    }

    private func load() async {
        do {
            family = try await app.call { () async throws(APIFailure) in try await app.api.family(team.id, email: email) }
            loadError = nil
        } catch {
            if case .server(let failure) = error, failure.status == 404 {
                // Removed (Remove family): back to the list
                changed()
                dismiss()
                return
            }
            if family == nil { loadError = error.message } else { actionError = error.message }
        }
    }

    /// Your private thread with them, on the Messages tab
    private func message(_ family: FamilyDetail) async {
        working = true
        defer { working = false }
        actionError = nil
        do {
            let opened = try await app.call { () async throws(APIFailure) in
                try await app.api.startTeamConversation(team.id, keys: [family.key], name: nil)
            }
            app.coachThreadToOpen = opened.id
        } catch {
            actionError = error.message
        }
    }

    private func sendInvite(_ family: FamilyDetail) async {
        working = true
        defer { working = false }
        actionError = nil
        do {
            // Emails the family: never retried by itself
            let sent = try await app.call { () async throws(APIFailure) in try await app.api.inviteFamilies(team.id, .one(family.email)) }
            banner = sent.summary
            changed()
            await load()
        } catch {
            actionError = error.message
        }
    }
}

/// A small action on a parent's line: a pill, still 44pt tall to tap.
private struct PillButtonStyle: ButtonStyle {
    var primary = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.btLabel)
            .foregroundStyle(primary ? Palette.onPrimary : Palette.primaryInk)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .background(primary ? Palette.primary : Palette.primarySoft, in: .capsule)
            .padding(.vertical, 4)
            .contentShape(.rect)
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.55)
    }
}

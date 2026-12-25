import SwiftUI

/// Settings' staff: everyone on it with their role, and for the owner a role
/// menu with Remove on each, the pending invites (copy, share, revoke) and
/// Add to the team staff, with the link to share when the email didn't go.
struct TeamStaffSection: View {
    let page: TeamSettings
    @Binding var working: String?
    @Binding var said: TeamSettingsView.Said?
    let act: (TeamSettingsAction, String) async -> TeamSettingsActed?
    @State private var email = ""
    @State private var role = "coach"
    @State private var made: StaffInviteMade?
    @State private var removing: TeamSettings.Member?
    @State private var revoking: TeamSettings.PendingInvite?
    @State private var copied: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            staffCard
            if !page.invites.isEmpty { invitesCard }
            if let form = page.invite { inviteCard(form) }
        }
        .confirmationDialog(
            "Remove \(removing?.name ?? "them") from the staff?",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            titleVisibility: .visible,
            presenting: removing
        ) { member in
            Button("Remove", role: .destructive) { Task { await act(.remove(member.userId), "staff") } }
                .accessibilityIdentifier("confirmRemoveStaff")
            Button("Keep them", role: .cancel) {}
        } message: { _ in
            Text("They lose access to the team's coach pages. If they're also a parent on the team, they keep the family side.")
        }
        .confirmationDialog(
            "Revoke the invite to \(revoking?.email ?? "them")?",
            isPresented: Binding(get: { revoking != nil }, set: { if !$0 { revoking = nil } }),
            titleVisibility: .visible,
            presenting: revoking
        ) { invite in
            Button("Revoke invite", role: .destructive) { Task { await act(.revoke(invite.id), "invite") } }
                .accessibilityIdentifier("confirmRevoke")
            Button("Keep it", role: .cancel) {}
        } message: { _ in
            Text("Its link stops working.")
        }
    }

    // MARK: The staff

    private var staffCard: some View {
        SettingsCard(title: "Team staff", hint: page.staff.intro) {
            VStack(spacing: 0) {
                ForEach(Array(page.staff.members.enumerated()), id: \.element.id) { index, member in
                    if index > 0 { Divider().overlay(Palette.line) }
                    memberRow(member)
                }
            }
            message("staff")
        }
    }

    private func memberRow(_ member: TeamSettings.Member) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(member.name).font(.btBodyStrong).foregroundStyle(Palette.ink).lineLimit(1)
                    if member.isMe { Text("(you)").font(.btSmall).foregroundStyle(Palette.muted) }
                }
                if let email = member.email {
                    Text(email).font(.btSmall).foregroundStyle(Palette.muted).lineLimit(1)
                }
                if member.isOwner {
                    Chip(text: "Owner", tone: .primary, systemImage: "crown").accessibilityHint(page.staff.ownerNote)
                }
            }
            Spacer(minLength: 8)
            if member.canChange {
                roleMenu(member)
            } else {
                Text(member.roleLabel).font(.btSmall).foregroundStyle(Palette.muted)
            }
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("staff-\(member.name)")
    }

    private func roleMenu(_ member: TeamSettings.Member) -> some View {
        Menu {
            Picker("Role", selection: Binding(get: { member.role }, set: { picked in
                guard picked != member.role else { return }
                Task { await act(.setRole(member.userId, picked), "staff") }
            })) {
                ForEach(page.staff.roles) { Text($0.label).tag($0.id) }
            }
            Divider()
            Button("Remove from staff", systemImage: "person.badge.minus", role: .destructive) { removing = member }
        } label: {
            HStack(spacing: 4) {
                Text(member.roleLabel).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").imageScale(.small)
            }
            .fixedSize()
        }
        .buttonStyle(PillButtonStyle())
        .disabled(working != nil)
        .accessibilityLabel("Role for \(member.name): \(member.roleLabel)")
        .accessibilityIdentifier("role-\(member.name)")
    }

    // MARK: Invites

    private var invitesCard: some View {
        SettingsCard(title: "Invites not accepted yet", hint: nil) {
            VStack(spacing: 0) {
                ForEach(Array(page.invites.enumerated()), id: \.element.id) { index, invite in
                    if index > 0 { Divider().overlay(Palette.line) }
                    inviteRow(invite)
                }
            }
        }
    }

    private func inviteRow(_ invite: TeamSettings.PendingInvite) -> some View {
        let label = invite.email ?? "Invite link"
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.btBodyStrong).foregroundStyle(Palette.ink).lineLimit(1)
                Text("\(invite.roleLabel) · \(copied == invite.id ? "Link copied" : invite.expires)").font(.btSmall).foregroundStyle(Palette.muted)
            }
            Spacer(minLength: 8)
            Menu {
                Button("Copy link", systemImage: "doc.on.doc") {
                    UIPasteboard.general.string = invite.url
                    copied = invite.id
                }
                if let url = URL(string: invite.url) {
                    ShareLink(item: url) { Label("Share link", systemImage: "square.and.arrow.up") }
                }
                Divider()
                Button("Revoke invite", systemImage: "xmark.circle", role: .destructive) { revoking = invite }
            } label: {
                Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(.rect)
            }
            .disabled(working != nil)
            .accessibilityLabel("Invite to \(label)")
            .accessibilityIdentifier("invite-\(label)")
        }
        .padding(.vertical, 6)
    }

    // MARK: Add to the team staff

    private var emailOK: Bool {
        let trimmed = email.trimmingCharacters(in: .whitespaces)
        return trimmed.contains("@") && trimmed.contains(".")
    }

    private func inviteCard(_ form: TeamSettings.InviteForm) -> some View {
        SettingsCard(title: "Add to the team staff", hint: form.intro) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Email").font(.btLabel).foregroundStyle(Palette.muted)
                TextField("coach@example.com", text: $email)
                    .keyboardType(.emailAddress)
                    .textContentType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .fieldFrame()
                    .accessibilityLabel("Email")
                    .accessibilityIdentifier("inviteEmail")
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Role").font(.btLabel).foregroundStyle(Palette.muted)
                Picker("Role", selection: $role) {
                    ForEach(page.staff.roles) { Text($0.label).tag($0.id) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("inviteRole")
            }
            message("invite")
            if let made { madeLink(made) }
            Button {
                Task { await sendInvite() }
            } label: {
                BusyLabel(title: "Send invite", busy: working == "invite")
            }
            .buttonStyle(.btPrimary)
            .disabled(working != nil || !emailOK)
            .accessibilityIdentifier("sendInvite")
        }
    }

    /// The invite's link, to share when the email didn't go
    private func madeLink(_ made: StaffInviteMade) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(made.url).font(.btSmall).foregroundStyle(Palette.ink).textSelection(.enabled).lineLimit(2)
            HStack(spacing: 8) {
                Button(copied == made.url ? "Copied" : "Copy link", systemImage: copied == made.url ? "checkmark" : "doc.on.doc") {
                    UIPasteboard.general.string = made.url
                    copied = made.url
                }
                .buttonStyle(PillButtonStyle())
                .accessibilityIdentifier("copyInviteLink")
                if let url = URL(string: made.url) {
                    ShareLink(item: url) { Label("Share link", systemImage: "square.and.arrow.up") }
                        .buttonStyle(PillButtonStyle())
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.canvas, in: .rect(cornerRadius: 12))
    }

    private func sendInvite() async {
        made = nil
        guard let done = await act(.invite(email: email.trimmingCharacters(in: .whitespaces), role: role), "invite") else { return }
        email = ""
        if let invite = done.invite {
            // Emailed: the sentence says so. Not emailed: it asks to share the link below it
            said = TeamSettingsView.Said(card: "invite", text: invite.message, error: false, warn: !invite.emailed)
            if !invite.emailed { made = invite }
        }
    }

    @ViewBuilder private func message(_ card: String) -> some View {
        if let said, said.card == card {
            if said.error { ErrorBanner(message: said.text) } else { BannerText(text: said.text, warn: said.warn) }
        }
    }
}

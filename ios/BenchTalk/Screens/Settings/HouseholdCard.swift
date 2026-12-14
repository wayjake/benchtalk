import SwiftUI

/// Settings → Your family, as on the web (FamilyMembersCard): one card per
/// youth team with the kids, and the parents and guardians who can see them.
/// Families add another parent (who gets an invite email), send an invite
/// again, or remove one, with no coach approval. Staff on the team, and the
/// person signed in, can only be changed by the coach.
struct HouseholdCard: View {
    let household: Household
    let showTeam: Bool
    let model: SettingsModel
    @State private var adding = false

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Your family").font(.btBodyStrong).foregroundStyle(Palette.ink)
                    if showTeam { Text(household.teamName).font(.btSmall).foregroundStyle(Palette.muted) }
                }
                .padding(16)

                ForEach(household.kids) { kid in
                    HStack(spacing: 12) {
                        InitialsTile(name: kid.name)
                        Text(kid.name).font(.btBodyStrong).foregroundStyle(Palette.ink)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                    .accessibilityElement(children: .combine)
                }

                Text("PARENTS AND GUARDIANS")
                    .font(.btCaption).foregroundStyle(Palette.muted)
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 4)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityLabel("Parents and guardians")

                ForEach(household.members) { member in
                    Divider().padding(.leading, 16)
                    MemberRow(member: member, household: household, model: model)
                }

                Divider().padding(.leading, 16)
                VStack(alignment: .leading, spacing: 10) {
                    Button {
                        adding = true
                    } label: {
                        Label("Add a parent or guardian", systemImage: "person.badge.plus")
                    }
                    .buttonStyle(.btRaised)
                    .accessibilityIdentifier("addFamilyMember")

                    if let error = model.householdError[household.teamId] {
                        ErrorBanner(message: error)
                    } else if let note = model.householdNote[household.teamId] {
                        Label(note.text, systemImage: note.warning ? "exclamationmark.triangle" : "checkmark")
                            .font(.btSmall)
                            .foregroundStyle(note.warning ? Palette.warning : Palette.success)
                            .accessibilityIdentifier("householdNote")
                    }
                    Text("Missing a player? Ask their coach to add your email to their contacts.")
                        .font(.btCaption).foregroundStyle(Palette.muted)
                }
                .padding(16)
            }
        }
        .sheet(isPresented: $adding) {
            AddFamilyMemberSheet(household: household, model: model)
        }
    }
}

private struct MemberRow: View {
    let member: Household.Member
    let household: Household
    let model: SettingsModel
    @State private var confirmingRemove = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(member.isYou ? "\(member.name) (you)" : member.name)
                        .font(.btBodyStrong).foregroundStyle(Palette.ink).lineLimit(1)
                    Text(member.email).font(.btSmall).foregroundStyle(Palette.muted).lineLimit(1)
                }
                Spacer(minLength: 8)
                if !member.isYou { Chip(text: status.text, tone: status.tone) }
            }
            .accessibilityElement(children: .combine)

            if member.staff && !member.isYou {
                Text("On the team staff. Ask your coach to make changes.").font(.btCaption).foregroundStyle(Palette.muted)
            }
            if member.canInvite || member.canRemove {
                HStack(spacing: 16) {
                    if member.canInvite {
                        Button {
                            Task { await model.changeHousehold(HouseholdBody(teamId: household.teamId, action: .invite, email: member.email)) }
                        } label: {
                            BusyLabel(title: "Send invite", busy: model.isBusy(household.teamId, member.email))
                        }
                        .buttonStyle(.btRaised)
                        .fixedSize()
                        .accessibilityLabel("Send \(member.firstName) an invite")
                    }
                    if member.canRemove {
                        Button(role: .destructive) {
                            confirmingRemove = true
                        } label: {
                            Label("Remove", systemImage: "xmark").foregroundStyle(Palette.danger)
                        }
                        .buttonStyle(.btQuiet)
                        .fixedSize()
                        .accessibilityLabel("Remove \(member.firstName)")
                        .alert("Remove \(member.firstName)?", isPresented: $confirmingRemove) {
                            Button("Remove", role: .destructive) {
                                Task { await model.changeHousehold(HouseholdBody(teamId: household.teamId, action: .remove, email: member.email)) }
                            }
                            Button("Cancel", role: .cancel) {}
                        } message: {
                            Text("They'll lose access to \(household.kidNames)'s schedule, messages and finances on \(household.teamName).")
                        }
                    }
                    Spacer(minLength: 0)
                }
                .disabled(model.householdBusy != nil)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var status: (text: String, tone: Chip.Tone) {
        switch member.status {
        case .joined: ("On the app", .success)
        case .invited: ("Invited", .neutral)
        case .expired: ("Invite expired", .warning)
        case .notInvited, .unknown: ("Not invited yet", .warning)
        }
    }
}

/// Name and email of another parent or guardian; they get an invite email.
private struct AddFamilyMemberSheet: View {
    let household: Household
    let model: SettingsModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var email = ""
    @State private var error: String?
    @State private var saving = false
    @FocusState private var focus: Field?

    private enum Field { case name, email }

    private var ready: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && email.contains("@") && !saving
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("They'll get an email invite to join BenchTalk as \(household.kidNames)'s family, and see the same schedule, messages and finances you do.")
                        .font(.btSmall).foregroundStyle(Palette.muted)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Name").font(.btLabel).foregroundStyle(Palette.ink)
                        TextField("Alex Garcia", text: $name)
                            .textContentType(.name)
                            .submitLabel(.next)
                            .focused($focus, equals: .name)
                            .fieldFrame(focused: focus == .name)
                            .onSubmit { focus = .email }
                            .accessibilityIdentifier("memberName")
                            .accessibilityLabel("Name")
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Email").font(.btLabel).foregroundStyle(Palette.ink)
                        TextField("alex@example.com", text: $email)
                            .textContentType(.emailAddress)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.send)
                            .focused($focus, equals: .email)
                            .fieldFrame(focused: focus == .email)
                            .onSubmit { Task { await save() } }
                            .accessibilityIdentifier("memberEmail")
                            .accessibilityLabel("Email")
                    }
                    if let error { ErrorBanner(message: error) }
                }
                .padding(20)
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    Task { await save() }
                } label: {
                    BusyLabel(title: "Add and invite", busy: saving)
                }
                .buttonStyle(.btPrimary)
                .disabled(!ready)
                .accessibilityIdentifier("addAndInvite")
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(.bar)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(ScreenGround())
            .navigationTitle("Add to your family")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .onAppear { focus = .name }
        }
        .interactiveDismissDisabled(saving)
    }

    private func save() async {
        guard ready else { return }
        saving = true
        defer { saving = false }
        let body = HouseholdBody(
            teamId: household.teamId, action: .add,
            name: name.trimmingCharacters(in: .whitespaces),
            email: email.trimmingCharacters(in: .whitespaces)
        )
        if let refused = await model.changeHousehold(body) {
            error = refused
        } else {
            dismiss()
        }
    }
}

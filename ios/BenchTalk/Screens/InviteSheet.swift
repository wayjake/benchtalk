import SwiftUI
import SafariServices

/// A family's invite link (/join/<code>, auth.join-invite), opened over whatever
/// the app shows. Signed out, it signs in with a code emailed to the invited
/// address, then joins; signed in, one tap joins. The rules are the web's
/// /join: a youth team's kids go to whoever is signed in, an adult team's
/// invite only to the invited email.
struct InviteSheet: View {
    let code: String

    @Environment(AppModel.self) private var model
    @State private var invite: FamilyInvite?
    @State private var loadError: APIFailure?
    @State private var error: APIFailure?
    @State private var busy = false
    @State private var path: [CodeStep] = []
    /// Signed in from this sheet: join as soon as /me arrives.
    @State private var joinWhenSignedIn = false
    @State private var joined: InviteAccepted?

    var body: some View {
        NavigationStack(path: $path) {
            content
                .navigationDestination(for: CodeStep.self) { step in
                    CodeEntryView(step: step)
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close", systemImage: "xmark") { close() }
                            .accessibilityIdentifier("closeInvite")
                    }
                }
        }
        .task { await load() }
        .onChange(of: model.me?.user.id) { _, signedIn in
            guard signedIn != nil, joinWhenSignedIn else { return }
            joinWhenSignedIn = false
            path = []
            Task { await join() }
        }
        .interactiveDismissDisabled(busy)
    }

    @ViewBuilder private var content: some View {
        if let joined {
            CenteredMessage(
                systemImage: "checkmark.circle",
                title: "You're in",
                message: "You're on \(joined.team.name). Your schedule, messages and the rest are in the app."
            ) {
                Button("Open BenchTalk") { close() }
                    .buttonStyle(.btPrimary)
                    .accessibilityIdentifier("inviteDone")
            }
            .background(EntryGround())
        } else if let invite {
            if invite.state == .pending {
                pending(invite)
            } else {
                used(invite)
            }
        } else if let loadError {
            if case .server(let failure) = loadError, failure.code == .notFound {
                CenteredMessage(systemImage: "exclamationmark.triangle", title: "Invite not found", message: "This link isn't valid. Ask your coach to send a new one.") {
                    Button("Close") { close() }.buttonStyle(.btRaised)
                }
                .background(EntryGround())
            } else {
                CenteredMessage(systemImage: "wifi.exclamationmark", title: "Couldn't open the invite", message: loadError.message) {
                    Button("Try again") { Task { await load() } }.buttonStyle(.btPrimary)
                }
                .background(EntryGround())
            }
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(EntryGround())
        }
    }

    // MARK: Used, expired, replaced

    private func used(_ invite: FamilyInvite) -> some View {
        let (title, message, icon): (String, String, String) = switch invite.state {
        case .accepted: ("You're already in", "This invite has been used. Sign in with \(invite.email) to see \(invite.team.name).", "checkmark.circle")
        case .expired: ("Invite expired", "This link has expired. Ask your coach to send a new one.", "clock")
        case .revoked: ("Invite replaced", "A newer invite was sent to your email. Use the link in that one.", "envelope")
        default: ("Invite not found", "This link isn't valid. Ask your coach to send a new one.", "exclamationmark.triangle")
        }
        return CenteredMessage(systemImage: icon, title: title, message: message) {
            Button("Close") { close() }.buttonStyle(.btRaised)
        }
        .background(EntryGround())
    }

    // MARK: Pending

    private func pending(_ invite: FamilyInvite) -> some View {
        EntryScroll {
            Text(invite.team.name)
                .font(.btLabel)
                .foregroundStyle(Palette.primary)
                .padding(.top, 12)
            Text(invite.adult ? "Join \(invite.team.name)" : "Join as \(invite.kidsFirstNames)'s family")
                .font(.btDisplay)
                .foregroundStyle(Palette.ink)
                .padding(.top, 4)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("inviteTitle")
            (Text(invite.coachName).font(.btBodyStrong).foregroundStyle(Palette.ink) + Text(" added you to the team."))
                .font(.btBody)
                .foregroundStyle(Palette.muted)
                .padding(.top, 8)

            VStack(alignment: .leading, spacing: 10) {
                point("calendar.badge.checkmark", "See games and practices, and RSVP in one tap")
                point("bubble.left.and.bubble.right", "Message the coaches and the team")
            }
            .padding(.top, 20)

            if let error {
                ErrorBanner(message: error.message).padding(.top, 20)
            }

            if let me = model.me {
                signedIn(invite, as: me.user.email).padding(.top, 28)
            } else {
                signedOut(invite).padding(.top, 28)
            }
        } footer: {
            EmptyView()
        }
        .toolbarVisibility(.visible, for: .navigationBar)
    }

    private func point(_ icon: String, _ text: String) -> some View {
        Label {
            Text(text).font(.btBody).foregroundStyle(Palette.ink)
        } icon: {
            Image(systemName: icon).foregroundStyle(Palette.primary)
        }
    }

    @ViewBuilder private func signedIn(_ invite: FamilyInvite, as email: String) -> some View {
        let other = email.lowercased() != invite.email.lowercased()
        if other {
            Note(text: invite.adult
                 ? "This invite is for \(invite.email), and you're signed in as \(email). On this team you sign in with your own email, so sign out, then join."
                 : "This invite was sent to \(invite.email). You're signed in as \(email), and \(invite.kidsFirstNames) will be added to that account.")
                .padding(.bottom, 16)
        }
        if other && invite.adult {
            Button {
                Task { await model.signOut() }
            } label: {
                Text("Sign out")
            }
            .buttonStyle(.btRaised)
            .accessibilityIdentifier("inviteSignOut")
        } else {
            Button {
                Task { await join() }
            } label: {
                BusyLabel(title: "Join the team", busy: busy)
            }
            .buttonStyle(.btPrimary)
            .disabled(busy)
            .accessibilityIdentifier("joinTeam")
        }
    }

    @ViewBuilder private func signedOut(_ invite: FamilyInvite) -> some View {
        if model.isOn(.authEmailCode) {
            (Text(model.isOn(.authEmailLink) ? "We'll email a sign-in link and a 6-digit code to " : "We'll email a 6-digit code to ") + Text(invite.email).font(.btBodyStrong).foregroundStyle(Palette.ink) + Text(" to sign you in."))
                .font(.btBody)
                .foregroundStyle(Palette.muted)
                .padding(.bottom, 16)
            Button {
                Task { await sendCode(to: invite.email) }
            } label: {
                BusyLabel(title: "Email me a code", busy: busy)
            }
            .buttonStyle(.btPrimary)
            .disabled(busy)
            .accessibilityIdentifier("inviteSendCode")
        } else {
            Text("Sign in with \(invite.email), then open the link again.")
                .font(.btBody)
                .foregroundStyle(Palette.muted)
        }
    }

    // MARK: Actions

    private func load() async {
        loadError = nil
        do throws(APIFailure) {
            invite = try await model.invite(code)
        } catch {
            loadError = error
        }
    }

    private func sendCode(to email: String) async {
        guard !busy else { return }
        busy = true
        error = nil
        defer { busy = false }
        do throws(APIFailure) {
            let sent = try await model.sendEmailCode(to: email)
            joinWhenSignedIn = true
            path.append(CodeStep(email: email, devCode: sent.devCode))
        } catch {
            self.error = error
        }
    }

    private func join() async {
        guard !busy else { return }
        busy = true
        error = nil
        defer { busy = false }
        do throws(APIFailure) {
            joined = try await model.acceptInvite(code)
            model.askForPushIfNew()
        } catch {
            // Used, expired or replaced since it was loaded: show which
            if case .server(let failure) = error, failure.code == .conflict, let fresh = try? await model.invite(code) {
                invite = fresh
            }
            self.error = error
        }
    }

    private func close() {
        model.pendingInvite = nil
    }
}

/// A sentence on a warning tint, with an icon: never colour alone.
private struct Note: View {
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "info.circle")
            Text(text).frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.btLabel)
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Palette.warningSoft, in: .rect(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}

/// The invite page on the web, for a build with the app's invite screen turned
/// off (NATIVE_FEATURES_OFF). In-app, since this app owns the link.
struct WebPageSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController { SFSafariViewController(url: url) }
    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

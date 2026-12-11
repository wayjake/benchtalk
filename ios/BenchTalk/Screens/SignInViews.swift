import SwiftUI

/// Signed out: the welcome once per install, then Sign in, then the code.
struct SignedOutFlow: View {
    @Environment(AppModel.self) private var model
    @State private var welcomed: Bool?
    @State private var path: [CodeStep] = []

    var body: some View {
        if welcomed ?? model.hasSeenWelcome {
            NavigationStack(path: $path) {
                SignInView { path.append($0) }
                    .navigationDestination(for: CodeStep.self) { step in
                        CodeEntryView(step: step)
                    }
            }
        } else {
            WelcomeView {
                model.hasSeenWelcome = true
                withAnimation { welcomed = true }
            }
        }
    }
}

struct CodeStep: Hashable {
    let email: String
    let devCode: String?
}

// MARK: Welcome

/// First run, before anyone has an account: what the app is, for each side.
struct WelcomeView: View {
    let onStart: () -> Void
    @State private var side = Side.family

    enum Side: String, CaseIterable, Identifiable {
        case family = "Parent or player"
        case staff = "Coach or team admin"
        var id: Self { self }
    }

    private struct Point: Identifiable {
        let systemImage: String
        let title: String
        let body: String
        var id: String { title }
    }

    private var points: [Point] {
        switch side {
        case .family: [
            Point(systemImage: "envelope", title: "No password to remember", body: "Type your email, then the code we send you. That's the whole sign-in."),
            Point(systemImage: "calendar.badge.checkmark", title: "Answer in one tap", body: "Going, Maybe or Can't go, right on the schedule."),
            Point(systemImage: "bell", title: "Know the moment plans change", body: "Changes come straight to your phone, with what moved marked."),
        ]
        case .staff: [
            Point(systemImage: "person.2.badge.plus", title: "Set up in minutes", body: "Add your players, then invite every family in one send. Siblings link up on their own."),
            Point(systemImage: "bubble.left", title: "Every family hears it", body: "Parents on the app get a notification, everyone else an email. You see who's read it."),
            Point(systemImage: "creditcard", title: "Fees without the chasing", body: "Venmo and Zelle payments arrive matched to the family, ready to confirm."),
        ]
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Lockup()
                    .padding(.top, 12)
                Text("The new team app")
                    .font(.btLabel)
                    .foregroundStyle(Palette.coralInk)
                    .padding(.top, 28)
                Text("Simple for parents. Quick to set up.")
                    .font(.btDisplay)
                    .foregroundStyle(Palette.ink)
                    .padding(.top, 6)
                    .accessibilityAddTraits(.isHeader)
                Text("Fast to open, nothing to learn. Your team's schedule, messages and fees in one place.")
                    .font(.btBody)
                    .foregroundStyle(Palette.muted)
                    .padding(.top, 12)

                Picker("I'm a", selection: $side.animation(.snappy)) {
                    ForEach(Side.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .controlSize(.large)
                .padding(.top, 24)

                VStack(alignment: .leading, spacing: 20) {
                    ForEach(points) { point in
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: point.systemImage)
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(Palette.coralInk)
                                .frame(width: 44, height: 44)
                                .background(Palette.surface, in: .rect(cornerRadius: 14))
                                .elevation(1)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(point.title).font(.btBodyStrong).foregroundStyle(Palette.ink)
                                Text(point.body).font(.btSmall).foregroundStyle(Palette.muted)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                .padding(.top, 24)
            }
            .padding(.horizontal, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 4) {
                Button("Get started", action: onStart).buttonStyle(.btPrimary)
                StartATeamLink()
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
        }
        .background(EntryGround())
    }
}

/// "New coach? Start a team": coach sign-up stays on the web for now.
struct StartATeamLink: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 4) {
            Text("New coach?").foregroundStyle(Palette.muted)
            Link("Start a team", destination: model.client.apiBase.appending(path: "user/signup"))
                .fontWeight(.semibold)
                .frame(minHeight: 44)
        }
        .font(.btSmall)
        .frame(maxWidth: .infinity)
    }
}

// MARK: Sign in

/// One email field for everyone, with "Use a password" for coaches. Each way
/// shows only while /config turns its feature on.
struct SignInView: View {
    let onCodeSent: (CodeStep) -> Void

    @Environment(AppModel.self) private var model
    @State private var usePassword: Bool?
    @State private var email = ""
    @State private var password = ""
    @State private var busy = false
    @State private var error: APIFailure?
    @FocusState private var focus: Field?

    enum Field { case email, password }

    private var codeOn: Bool { model.isOn(.authEmailCode) }
    private var passwordOn: Bool { model.isOn(.authPassword) }
    private var passwordMode: Bool { usePassword ?? !codeOn }
    private var trimmedEmail: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        EntryScroll {
                Lockup().padding(.top, 28)
                Text("Sign in")
                    .font(.btDisplay)
                    .foregroundStyle(Palette.ink)
                    .padding(.top, 40)
                    .accessibilityAddTraits(.isHeader)

                if !codeOn && !passwordOn {
                    Text("Signing in isn't available in this version of the app yet.")
                        .font(.btBody)
                        .foregroundStyle(Palette.muted)
                        .padding(.top, 8)
                } else {
                    form
                }
        } footer: {
            StartATeamLink()
        }
        .toolbarVisibility(.hidden, for: .navigationBar)
        .onAppear { if email.isEmpty { email = model.lastEmail } }
    }

    @ViewBuilder private var form: some View {
        Text(passwordMode ? "For coaches and anyone who set a password." : (model.isOn(.authEmailLink) ? "Use the email your coach has for you. We'll email you a link to tap and a 6-digit code." : "Use the email your coach has for you. We'll send you a 6-digit code."))
            .font(.btBody)
            .foregroundStyle(Palette.muted)
            .padding(.top, 8)

        Text("Email").font(.btLabel).foregroundStyle(Palette.ink).padding(.top, 28)
        TextField("you@example.com", text: $email)
            .textContentType(passwordMode ? .username : .emailAddress)
            .keyboardType(.emailAddress)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(passwordMode ? .next : .send)
            .focused($focus, equals: .email)
            .onSubmit { if passwordMode { focus = .password } else { submit() } }
            .fieldFrame(focused: focus == .email)
            .padding(.top, 8)
            .accessibilityLabel("Email")
            .accessibilityIdentifier("email")

        if passwordMode {
            Text("Password").font(.btLabel).foregroundStyle(Palette.ink).padding(.top, 16)
            SecureField("Password", text: $password)
                .textContentType(.password)
                .submitLabel(.go)
                .focused($focus, equals: .password)
                .onSubmit(submit)
                .fieldFrame(focused: focus == .password)
                .padding(.top, 8)
                .accessibilityIdentifier("password")
        }

        if let error {
            ErrorBanner(message: error.message).padding(.top, 16)
        }

        Button(action: submit) {
            BusyLabel(title: passwordMode ? "Sign in" : "Send code", busy: busy)
        }
        .buttonStyle(.btPrimary)
        .disabled(busy || trimmedEmail.isEmpty || (passwordMode && password.isEmpty))
        .padding(.top, 16)
        .accessibilityIdentifier("submit")

        if passwordMode && codeOn {
            Button("Email me a code instead") { switchMode(toPassword: false) }
                .buttonStyle(.btQuiet)
                .padding(.top, 12)
        } else if !passwordMode && passwordOn {
            HStack(spacing: 12) {
                Rectangle().fill(Palette.line).frame(height: 1)
                Text("Coaches").font(.btSmall).foregroundStyle(Palette.subtle)
                Rectangle().fill(Palette.line).frame(height: 1)
            }
            .accessibilityHidden(true)
            .padding(.top, 28)
            Button("Use a password") { switchMode(toPassword: true) }
                .buttonStyle(.btRaised)
                .padding(.top, 16)
        }
    }

    private func switchMode(toPassword: Bool) {
        error = nil
        withAnimation(.snappy) { usePassword = toPassword }
        focus = toPassword && !trimmedEmail.isEmpty ? .password : .email
    }

    private func submit() {
        guard !busy, !trimmedEmail.isEmpty else { return }
        focus = nil
        busy = true
        error = nil
        Task {
            defer { busy = false }
            do throws(APIFailure) {
                if passwordMode {
                    try await model.signIn(email: trimmedEmail, password: password)
                } else {
                    let sent = try await model.sendEmailCode(to: trimmedEmail)
                    onCodeSent(CodeStep(email: trimmedEmail, devCode: sent.devCode))
                }
            } catch {
                self.error = error
            }
        }
    }
}

// MARK: The code

/// Six boxes drawn over one field: `.oneTimeCode` so Mail's code autofills,
/// and VoiceOver reads a single field.
struct CodeEntryView: View {
    let step: CodeStep

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var busy = false
    @State private var error: APIFailure?
    @State private var resendAt = Date.now.addingTimeInterval(30)
    @State private var resent = false
    @FocusState private var focused: Bool

    var body: some View {
        EntryScroll {
                Text("Check your email")
                    .font(.btDisplay)
                    .foregroundStyle(Palette.ink)
                    .padding(.top, 8)
                    .accessibilityAddTraits(.isHeader)
                Text(model.isOn(.authEmailLink) ? "Tap the link in the email on this phone, or enter the 6-digit code we sent to" : "We sent a 6-digit code to")
                    .font(.btBody)
                    .foregroundStyle(Palette.muted)
                    .padding(.top, 8)
                HStack(spacing: 12) {
                    Text(step.email)
                        .font(.btBodyStrong)
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 0)
                    Button("Change") { dismiss() }
                        .font(.btLabel)
                        .frame(minHeight: 44)
                        .padding(.horizontal, 10)
                }
                .padding(.leading, 14)
                .padding(.trailing, 4)
                .frame(minHeight: 50)
                .background(Palette.surface, in: .rect(cornerRadius: 14))
                .elevation(1)
                .padding(.top, 12)

                Text("Code").font(.btLabel).foregroundStyle(Palette.ink).padding(.top, 28)
                codeBoxes.padding(.top, 8)
                Text(model.isOn(.authEmailLink) ? "The link and code work once and expire in 20 minutes." : "The code works once and expires in 20 minutes.")
                    .font(.btSmall)
                    .foregroundStyle(Palette.muted)
                    .padding(.top, 12)

                #if DEBUG
                if let dev = step.devCode {
                    Button("Use the dev server's code, \(dev)") { code = dev; submit() }
                        .buttonStyle(.btQuiet)
                        .padding(.top, 8)
                        .accessibilityIdentifier("devCode")
                }
                #endif

                if let error {
                    ErrorBanner(message: error.message).padding(.top, 16)
                }

                Button(action: submit) { BusyLabel(title: "Sign in", busy: busy) }
                    .buttonStyle(.btPrimary)
                    .disabled(busy || code.count != 6)
                    .padding(.top, 24)

                resendButton.padding(.top, 12)
        } footer: {
            Text("Codes go only to emails on a team's roster. Not getting one? Ask your coach which email they have.")
                .font(.btSmall)
                .foregroundStyle(Palette.muted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { focused = true }
    }

    private var codeBoxes: some View {
        let digits = Array(code)
        return ZStack {
            HStack(spacing: 8) {
                ForEach(0..<6, id: \.self) { index in
                    let current = focused && index == min(digits.count, 5)
                    Text(index < digits.count ? String(digits[index]) : " ")
                        .font(.custom(FontName.semibold, size: 26, relativeTo: .title))
                        .monospacedDigit()
                        .foregroundStyle(Palette.ink)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(Palette.surface, in: .rect(cornerRadius: 14))
                        .overlay {
                            RoundedRectangle(cornerRadius: 14)
                                .strokeBorder(current ? Palette.primary : Palette.field, lineWidth: current ? 2 : 1)
                        }
                        .elevation(1)
                }
            }
            .accessibilityHidden(true)
            TextField("", text: $code)
                .textContentType(.oneTimeCode)
                .keyboardType(.numberPad)
                .focused($focused)
                .foregroundStyle(.clear)
                .tint(.clear)
                .frame(maxWidth: .infinity, minHeight: 56)
                .contentShape(.rect)
                .accessibilityLabel("Code")
                .accessibilityValue(code.isEmpty ? "Empty" : code.map(String.init).joined(separator: " "))
                .accessibilityIdentifier("code")
                .onChange(of: code) { _, typed in
                    let clean = String(typed.filter(\.isNumber).prefix(6))
                    if clean != typed { code = clean }
                    if clean.count == 6 { submit() }
                }
        }
        .onTapGesture { focused = true }
    }

    private var resendButton: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let left = max(0, Int(resendAt.timeIntervalSince(context.date).rounded(.up)))
            Button(left > 0 ? "No email? Send a new code in 0:\(String(format: "%02d", left))" : (resent ? "Sent. Send another code" : "No email? Send a new code")) {
                resend()
            }
            .font(.btSmall)
            .foregroundStyle(left > 0 ? Palette.subtle : Palette.primary)
            .frame(maxWidth: .infinity, minHeight: 44)
            .disabled(left > 0 || busy)
        }
    }

    private func resend() {
        error = nil
        code = ""
        resendAt = .now.addingTimeInterval(30)
        Task {
            do throws(APIFailure) {
                _ = try await model.sendEmailCode(to: step.email)
                resent = true
            } catch {
                self.error = error
            }
        }
    }

    private func submit() {
        guard !busy, code.count == 6 else { return }
        busy = true
        error = nil
        Task {
            defer { busy = false }
            do throws(APIFailure) {
                try await model.verifyEmailCode(email: step.email, code: code)
            } catch {
                self.error = error
                code = ""
                focused = true
            }
        }
    }
}

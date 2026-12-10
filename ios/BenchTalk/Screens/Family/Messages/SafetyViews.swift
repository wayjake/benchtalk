import SwiftUI

/// Before someone's first post: the terms, and Agree (account.terms; both
/// stores require it for anything people post). `done(true)` once agreed.
struct TermsSheet: View {
    let done: (Bool) -> Void
    @Environment(AppModel.self) private var app
    @State private var agreeing = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Before you post")
                        .font(.btDisplay)
                        .foregroundStyle(Palette.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text("BenchTalk is for your team. Be kind, keep it about the team, and don't post anything you wouldn't want the other families to see. Coaches can remove messages, and anyone can report one.")
                        .font(.btBody)
                        .foregroundStyle(Palette.ink)
                    if let url = app.config?.links?.terms {
                        Link(destination: url) { Label("Read the terms", systemImage: "doc.text") }
                            .font(.btBodyStrong)
                    }
                    if let error { ErrorBanner(message: error) }
                    Button {
                        Task {
                            agreeing = true
                            defer { agreeing = false }
                            do {
                                try await app.acceptTerms()
                                done(true)
                            } catch {
                                self.error = (error as? APIFailure)?.message ?? APIFailure.unreadable.message
                            }
                        }
                    } label: {
                        BusyLabel(title: "Agree and send", busy: agreeing)
                    }
                    .buttonStyle(.btPrimary)
                    .disabled(agreeing)
                    .accessibilityIdentifier("agreeTerms")
                }
                .padding(24)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Not now") { done(false) } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// The people this person has blocked, with Unblock. In Settings (`embedded`,
/// pushed on its stack), or from the account menu as a sheet when Settings is off.
struct BlockedPeopleView: View {
    var embedded = false
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var people: [BlockedPeople.Person]?
    @State private var error: String?
    @State private var busy: String?

    var body: some View {
        if embedded {
            list
        } else {
            NavigationStack {
                list.toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
            }
        }
    }

    private var list: some View {
            Group {
                if let people {
                    if people.isEmpty {
                        CenteredMessage(systemImage: "hand.raised", title: "Nobody blocked",
                                        message: "Block someone from one of their messages: you stop seeing what they post, and they aren't told.") {
                            EmptyView()
                        }
                    } else {
                        List(people, id: \.id) { person in
                            HStack {
                                Text(person.name ?? "Someone").font(.btBody)
                                Spacer()
                                Button(busy == person.id ? "Unblocking…" : "Unblock") {
                                    Task { await unblock(person) }
                                }
                                .disabled(busy != nil)
                            }
                            .frame(minHeight: 44)
                        }
                    }
                } else if let error {
                    CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load the list", message: error) {
                        Button("Try again") { Task { await load() } }.buttonStyle(.btPrimary)
                    }
                } else {
                    ProgressView()
                }
            }
            .navigationTitle("Blocked people")
            .navigationBarTitleDisplayMode(.inline)
            .task { await load() }
    }

    private func load() async {
        do {
            people = try await app.call { () async throws(APIFailure) in try await app.api.blocked() }.blocked
            error = nil
        } catch {
            self.error = error.message
        }
    }

    private func unblock(_ person: BlockedPeople.Person) async {
        busy = person.id
        defer { busy = nil }
        do {
            try await app.call { () async throws(APIFailure) in try await app.api.setBlocked(person.id, false) }
            people?.removeAll { $0.id == person.id }
            app.blocksChanged()
        } catch {
            self.error = error.message
        }
    }
}

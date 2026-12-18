import SwiftUI

/// What people on the team reported, as the web's Reports page
/// (messages.reports): Remove it takes the message, post or comment down for
/// everyone (asked first), Dismiss or Mark handled closes the report. A report
/// about you has no buttons: BenchTalk reviews it. The server says which
/// buttons each report has and what they're called.
struct ReportsView: View {
    let teamId: String
    @Environment(AppModel.self) private var app
    @State private var reports: TeamReports?
    @State private var loadError: String?
    @State private var working: String?
    @State private var errors: [String: String] = [:]
    @State private var removing: TeamReports.Report?

    var body: some View {
        Group {
            if let reports {
                content(reports)
            } else if let loadError {
                CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load the reports", message: loadError) {
                    Button("Try again") { Task { await load() } }.buttonStyle(.btPrimary)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(ScreenGround())
        .navigationTitle("Reports")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .confirmationDialog(
            reports?.words.removeConfirm ?? "Remove it for everyone?",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            titleVisibility: .visible,
            presenting: removing
        ) { report in
            Button(report.removeLabel, role: .destructive) { Task { await resolve(report, .remove) } }
                .accessibilityIdentifier("confirmRemove")
            Button("Keep it", role: .cancel) {}
        }
    }

    private func content(_ reports: TeamReports) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(reports.words.intro)
                    .font(.btSmall)
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                if reports.open.isEmpty {
                    Card {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(reports.words.emptyTitle).font(.btBodyStrong).foregroundStyle(Palette.ink)
                            Text(reports.words.empty).font(.btSmall).foregroundStyle(Palette.muted)
                        }
                        .padding(20)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("noReports")
                }
                ForEach(reports.open) { report in
                    card(report, words: reports.words)
                }
                if !reports.handled.isEmpty {
                    handled(reports)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .refreshable { await load() }
    }

    private func card(_ report: TeamReports.Report, words: TeamReports.Words) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Chip(text: report.reasonLabel, tone: report.urgent ? .danger : .warning, systemImage: report.urgent ? "exclamationmark.triangle" : "flag")
                Text("\(report.byline) · \(MessageFormat.messageTime(report.createdAt))")
                    .font(.btSmall)
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                if let excerpt = report.excerpt {
                    Text(excerpt)
                        .font(.btBody)
                        .foregroundStyle(Palette.ink)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Palette.canvas, in: .rect(cornerRadius: 12))
                }
                if let details = report.details {
                    Text("“\(details)”").font(.btSmall).foregroundStyle(Palette.muted)
                }
                if let error = errors[report.id] {
                    ErrorBanner(message: error)
                }
                if report.canResolve {
                    actions(report)
                } else {
                    Text(words.aboutYou).font(.btSmall).foregroundStyle(Palette.muted)
                }
            }
            .padding(20)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("report")
    }

    private func actions(_ report: TeamReports.Report) -> some View {
        HStack(spacing: 12) {
            if report.canRemove {
                Button {
                    removing = report
                } label: {
                    BusyLabel(title: report.removeLabel, busy: working == report.id + ":remove").frame(maxWidth: .infinity)
                }
                .buttonStyle(.btDanger)
                .accessibilityIdentifier("removeReported")
            }
            Button {
                Task { await resolve(report, .dismiss) }
            } label: {
                BusyLabel(title: report.dismissLabel, busy: working == report.id + ":dismiss").frame(maxWidth: .infinity)
            }
            .buttonStyle(.btRaised)
            .accessibilityIdentifier("dismissReport")
        }
        .disabled(working != nil)
    }

    private func handled(_ reports: TeamReports) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(reports.words.handled)
                .font(.btLabel)
                .foregroundStyle(Palette.muted)
                .accessibilityAddTraits(.isHeader)
            Card {
                ForEach(Array(reports.handled.enumerated()), id: \.element.id) { index, row in
                    if index > 0 { Divider().overlay(Palette.line).padding(.leading, 20) }
                    HStack(spacing: 12) {
                        Text(row.line).font(.btSmall).foregroundStyle(Palette.ink).lineLimit(2)
                        Spacer(minLength: 8)
                        Chip(text: row.statusLabel, tone: row.removed ? .success : .neutral)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("handledReport")
                }
            }
        }
    }

    private func load() async {
        do {
            reports = try await app.call { () async throws(APIFailure) -> TeamReports in
                try await app.api.teamReports(teamId)
            }
            loadError = nil
        } catch {
            if reports == nil { loadError = error.message }
        }
    }

    private func resolve(_ report: TeamReports.Report, _ body: ResolveReportBody) async {
        working = report.id + ":" + body.action
        defer { working = nil }
        do {
            let now = try await app.call { () async throws(APIFailure) -> TeamReports in
                try await app.api.resolveReport(teamId, report.id, body)
            }
            errors[report.id] = nil
            withAnimation { reports = now }
        } catch {
            // Someone else closed it: show the list as it is now
            if case .server(let server) = error, server.status == 409 || server.status == 404 {
                await load()
            } else {
                errors[report.id] = error.message
            }
        }
    }
}

import SwiftUI

/// One post: its photos or video, who liked it, and the comments, with a box
/// to add one, as the web's post page (app/components/feed/PostDetail.tsx).
/// Changes go back to the feed's copy of the post.
struct PostView: View {
    let postId: String
    let feed: FeedModel?
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var model: PostModel?
    @State private var askingTerms = false
    @State private var reportingPost = false
    @State private var reportedPost = false
    @State private var confirmingDelete = false
    @State private var reportingComment: PostComment?
    @State private var reportedComment: PostComment?
    @State private var deletingComment: PostComment?
    @FocusState private var typing: Bool

    var body: some View {
        Group {
            if let model { content(model) } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
        .background(ScreenGround())
        .navigationTitle("Post")
        .navigationBarTitleDisplayMode(.inline)
        // The comment box sits at the bottom instead
        .toolbarVisibility(.hidden, for: .tabBar)
        .task {
            if model == nil { model = PostModel(postId: postId, app: app) }
            await model?.load()
        }
    }

    @ViewBuilder
    private func content(_ model: PostModel) -> some View {
        if model.gone {
            CenteredMessage(systemImage: "photo.on.rectangle", title: "This post was deleted", message: "It isn't on the team's feed anymore.") {
                Button("Back to the feed") { dismiss() }.buttonStyle(.btPrimary)
            }
            .onAppear { feed?.remove(postId) }
        } else if let detail = model.detail {
            page(model, detail)
                .onChange(of: detail.post) { _, post in feed?.update(post) }
        } else if let error = model.loadError {
            CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load this post", message: error) {
                Button("Try again") { Task { await model.load() } }.buttonStyle(.btPrimary)
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func page(_ model: PostModel, _ detail: PostDetail) -> some View {
        let post = detail.post
        return ScrollView {
            Card {
                PostHeader(post: post, report: post.canReport ? { reportingPost = true } : nil,
                           delete: post.canDelete ? { confirmingDelete = true } : nil)
                MediaCarousel(media: post.media, caption: post.caption, whole: true)
                PostActions(stats: post.stats, like: { Task { await model.toggleLike() } }, comments: { typing = true })
                VStack(alignment: .leading, spacing: 12) {
                    if let caption = post.caption {
                        (Text(post.author.name).font(.btLabel) + Text(" ") + Text(caption).font(.btBody))
                            .foregroundStyle(Palette.ink)
                    }
                    if let likedBy = detail.likedBy {
                        (Text("Liked by ") + Text(likedBy).font(.btLabel).foregroundStyle(Palette.ink))
                            .font(.btSmall)
                            .foregroundStyle(Palette.muted)
                            .accessibilityIdentifier("likedBy")
                    }
                    Divider().overlay(Palette.line)
                    if detail.comments.isEmpty {
                        Text("No comments yet.").font(.btSmall).foregroundStyle(Palette.muted)
                    } else {
                        ForEach(detail.comments) { comment in
                            CommentRow(comment: comment, deleting: model.deleting.contains(comment.id),
                                       report: comment.canReport ? { reportingComment = comment } : nil,
                                       delete: comment.canDelete ? { deletingComment = comment } : nil)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await model.load() }
        .safeAreaInset(edge: .bottom) { composer(model) }
        .sheet(isPresented: $askingTerms) {
            TermsSheet { agreed in
                askingTerms = false
                if agreed { Task { await model.send() } }
            }
        }
        .reportDialog(isPresented: $reportingPost, what: "post") { reason in
            if await model.report("post", post.id, reason: reason) { reportedPost = true }
        }
        .blockOffer(isPresented: $reportedPost, author: post.author) { await block(post.author, model) }
        .confirmationDialog("Delete this post?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                Task { if await model.deletePost() { feed?.remove(post.id); dismiss() } }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Its photos, videos, likes and comments are deleted for everyone.")
        }
        .reportDialog(isPresented: Binding(get: { reportingComment != nil }, set: { if !$0 { reportingComment = nil } }), what: "comment") { reason in
            guard let comment = reportingComment else { return }
            if await model.report("comment", comment.id, reason: reason) { reportedComment = comment }
        }
        .alert("Reported", isPresented: Binding(get: { reportedComment != nil }, set: { if !$0 { reportedComment = nil } }), presenting: reportedComment) { comment in
            Button("Block \(comment.author.firstName)", role: .destructive) { Task { await block(comment.author, model) } }
            Button("Not now", role: .cancel) {}
        } message: { comment in
            Text("Thanks for telling us. Block \(comment.author.firstName) too? You won't see what they post, and they won't be told.")
        }
        .confirmationDialog("Delete this comment?", isPresented: Binding(get: { deletingComment != nil }, set: { if !$0 { deletingComment = nil } }),
                            titleVisibility: .visible, presenting: deletingComment) { comment in
            Button("Delete", role: .destructive) { Task { await model.delete(comment) } }
            Button("Cancel", role: .cancel) {}
        }
        .alert("That didn't work", isPresented: Binding(get: { model.actionError != nil }, set: { if !$0 { model.actionError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.actionError ?? "")
        }
    }

    /// Their posts leave the feed too; blocking the post's own author goes back to it.
    private func block(_ author: FeedAuthor, _ model: PostModel) async {
        let wasAuthor = author.id == model.detail?.post.author.id
        guard await model.block(author) else { return }
        feed?.removePosts(by: author.id)
        if wasAuthor { dismiss() }
    }

    /// Above the keyboard: the comment box and send.
    private func composer(_ model: PostModel) -> some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Add a comment…", text: Binding(get: { model.draft }, set: { model.draft = Self.capped($0) }), axis: .vertical)
                .font(.btBody)
                .lineLimit(1...5)
                .focused($typing)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(minHeight: 44)
                .background(Palette.surface, in: .rect(cornerRadius: 22))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(Palette.field, lineWidth: 1))
                .accessibilityIdentifier("commentBox")
            Button {
                if app.needsTerms { askingTerms = true } else { Task { await model.send() } }
            } label: {
                Group {
                    if model.sending { ProgressView().tint(Palette.onPrimary) } else { Image(systemName: "paperplane.fill") }
                }
                .font(.system(size: 18))
                .foregroundStyle(Palette.onPrimary)
                .frame(width: 44, height: 44)
                .background(Palette.primary, in: .circle)
            }
            .buttonStyle(.plain)
            .disabled(!model.canSend)
            .opacity(model.canSend || model.sending ? 1 : 0.4)
            .accessibilityLabel("Post comment")
            .accessibilityIdentifier("sendComment")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }
}

extension PostView {
    /// 1,000 as the server counts (UTF-16 units, as JavaScript does), so an
    /// emoji-heavy comment is cut here rather than refused there.
    nonisolated static func capped(_ text: String, to limit: Int = 1000) -> String {
        guard text.utf16.count > limit else { return text }
        var out = ""
        for character in text {
            if out.utf16.count + String(character).utf16.count > limit { break }
            out.append(character)
        }
        return out
    }
}

/// A comment: who (with a staff badge), what, when, and Delete or Report.
struct CommentRow: View {
    let comment: PostComment
    let deleting: Bool
    let report: (() -> Void)?
    let delete: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            InitialsTile(name: comment.author.name, round: true).scaleEffect(0.8).frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(comment.author.name).font(.btLabel).foregroundStyle(Palette.ink).lineLimit(1)
                    if let role = comment.author.role?.label { Chip(text: role, tone: .primary).fixedSize() }
                }
                Text(comment.body).font(.btBody).foregroundStyle(Palette.ink).textSelection(.enabled)
                HStack(spacing: 4) {
                    Text(deleting ? "Deleting…" : MessageFormat.messageTime(comment.createdAt))
                    if !deleting, let delete {
                        Text("·")
                        Button("Delete", action: delete)
                            .font(.btCaption)
                            // 44pt to tap without spacing the line out
                            .padding(.vertical, 14)
                            .padding(.horizontal, 8)
                            .contentShape(.rect)
                            .padding(.vertical, -14)
                            .padding(.horizontal, -8)
                            .accessibilityLabel("Delete your comment")
                    } else if !deleting, let report {
                        Text("·")
                        Button("Report", action: report)
                            .font(.btCaption)
                            // 44pt to tap without spacing the line out
                            .padding(.vertical, 14)
                            .padding(.horizontal, 8)
                            .contentShape(.rect)
                            .padding(.vertical, -14)
                            .padding(.horizontal, -8)
                            .accessibilityLabel("Report \(comment.author.firstName)'s comment")
                    }
                }
                .font(.btCaption)
                .foregroundStyle(Palette.muted)
                .tint(Palette.muted)
            }
            Spacer(minLength: 0)
        }
        .opacity(deleting ? 0.5 : 1)
    }
}

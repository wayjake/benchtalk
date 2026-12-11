import AVKit
import SwiftUI

/// The family Feed tab: the team's photos and videos, newest first, with likes
/// and comments, as the web's feed (app/components/feed/FeedTimeline.tsx).
/// New post (feed.post) opens the composer; the post goes on top when it's made.
struct FeedView: View {
    let me: Me
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @State private var model: FeedModel?
    @State private var path: [String] = []
    @State private var composing = false

    /// The teams they can post to: every team they have kids on
    private var teams: [ComposeModel.Team] {
        var seen = Set<String>()
        return me.family.compactMap { kid in
            seen.insert(kid.teamId).inserted ? ComposeModel.Team(id: kid.teamId, name: kid.teamName) : nil
        }
    }

    private var canPost: Bool { app.isOn(.feedPost) && !teams.isEmpty }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if let model { content(model) } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
            }
            .background(ScreenGround())
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Lockup(tile: 32).fixedSize() }
                    .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .topBarTrailing) { AccountMenu(me: me) }
            }
            .navigationDestination(for: String.self) { postId in
                PostView(postId: postId, feed: model)
            }
        }
        .task {
            if model == nil { model = FeedModel(app: app) }
            await model?.load()
        }
        // Only back from the background: a system alert (a saved password, a
        // permission) passes through inactive, and reloading then would drop
        // every page scrolled to
        .onChange(of: scenePhase) { old, phase in
            if old == .background, phase != .background { Task { await model?.load() } }
        }
        .onChange(of: app.blocksVersion) { Task { await model?.load() } }
        // A tapped notification about a post (a new post, a comment on yours)
        .onChange(of: app.push.pending, initial: true) { _, route in
            guard case .feed(let id?) = route else { return }
            app.push.pending = nil
            path = [id]
        }
        .sheet(isPresented: $composing) {
            ComposeView(teams: teams) { post in model?.added(post) }
        }
    }

    @ViewBuilder
    private func content(_ model: FeedModel) -> some View {
        if model.loaded {
            list(model)
        } else if let error = model.loadError {
            CenteredMessage(systemImage: "wifi.exclamationmark", title: "Can't load the feed", message: error) {
                Button {
                    Task { await model.load() }
                } label: {
                    BusyLabel(title: "Try again", busy: model.loading)
                }
                .buttonStyle(.btPrimary)
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func list(_ model: FeedModel) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Feed")
                        .font(.btDisplay)
                        .foregroundStyle(Palette.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(canPost ? "Photos and videos from the team." : "Photos and videos from the team. To post one, use BenchTalk on the web for now.")
                        .font(.btSmall)
                        .foregroundStyle(Palette.muted)
                }
                .padding(.horizontal, 4)
                .padding(.top, 8)

                if canPost {
                    Button {
                        composing = true
                    } label: {
                        Label("New post", systemImage: "plus")
                    }
                    .buttonStyle(.btPrimary)
                    .accessibilityIdentifier("newPost")
                }

                if app.updateAvailable { UpdateAvailableCard() }

                if model.posts.isEmpty {
                    Card {
                        VStack(spacing: 8) {
                            Image(systemName: "photo.on.rectangle")
                                .font(.system(size: 32))
                                .foregroundStyle(Palette.subtle)
                                .accessibilityHidden(true)
                            Text("No posts yet").font(.btBodyStrong).foregroundStyle(Palette.ink)
                            Text("Photos and videos the team shares show up here.")
                                .font(.btSmall)
                                .foregroundStyle(Palette.muted)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(24)
                    }
                }

                ForEach(model.posts) { post in
                    PostCard(post: post, feed: model, open: { path.append(post.id) })
                }

                // On screen, it asks for the next page, and asks again whenever the
                // list changes or stops being busy: a request made mid-reload is
                // dropped, and onAppear alone would never ask again.
                if model.hasMore {
                    if model.pageFailed {
                        Button("Load more") { Task { await model.loadMore() } }
                            .buttonStyle(.bordered)
                            .frame(maxWidth: .infinity)
                            .padding()
                    } else {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding()
                            .task(id: PageTrigger(last: model.posts.last?.id, busy: model.loading || model.loadingMore)) {
                                // Its own Task: the id turns busy as the request starts, which cancels this one
                                if !model.loading && !model.loadingMore { Task { await model.loadMore() } }
                            }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .refreshable { await model.load() }
        .alert("That didn't work", isPresented: Binding(get: { model.actionError != nil }, set: { if !$0 { model.actionError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.actionError ?? "")
        }
    }
}

// MARK: One post in the list

/// A post in the feed: who and when, the photos or video, the heart and the
/// comment count, the caption. Tapping the comments opens the post.
struct PostCard: View {
    let post: FeedPost
    let feed: FeedModel
    let open: () -> Void
    @State private var reporting = false
    @State private var reported = false
    @State private var confirmingDelete = false

    var body: some View {
        Card {
            PostHeader(post: post, report: post.canReport ? { reporting = true } : nil,
                       delete: post.canDelete ? { confirmingDelete = true } : nil)
            MediaCarousel(media: post.media, caption: post.caption)
            PostActions(stats: post.stats, like: { Task { await feed.toggleLike(post) } }, comments: open)
            if let caption = post.caption {
                (Text(post.author.name).font(.btLabel) + Text(" ") + Text(caption).font(.btBody))
                    .foregroundStyle(Palette.ink)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .reportDialog(isPresented: $reporting, what: "post") { reason in
            if await feed.report(post, reason: reason) { reported = true }
        }
        .blockOffer(isPresented: $reported, author: post.author) { await feed.block(post.author) }
        .confirmationDialog("Delete this post?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { Task { await feed.delete(post) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Its photos, videos, likes and comments are deleted for everyone.")
        }
    }
}

/// Avatar, name with a staff badge, when, and (with several teams) which team.
/// The ••• menu has Report or Delete when the server allows them.
struct PostHeader: View {
    let post: FeedPost
    let report: (() -> Void)?
    let delete: (() -> Void)?

    var body: some View {
        HStack(spacing: 12) {
            InitialsTile(name: post.author.name, round: true)
            VStack(alignment: .leading, spacing: 2) {
                // Name and staff badge on one line when they fit, else the badge goes under the name
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) { name; badge }
                    VStack(alignment: .leading, spacing: 4) { name; badge }
                }
                Text([MessageFormat.messageTime(post.createdAt), post.teamName].compactMap(\.self).joined(separator: " · "))
                    .font(.btCaption)
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if report != nil || delete != nil {
                Menu {
                    if let report { Button("Report post", systemImage: "flag", action: report) }
                    if let delete { Button("Delete post", systemImage: "trash", role: .destructive, action: delete) }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .accessibilityLabel("More for \(post.author.firstName)'s post")
                .accessibilityIdentifier("postMenu")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .accessibilityElement(children: .contain)
    }

    private var name: some View {
        Text(post.author.name).font(.btBodyStrong).foregroundStyle(Palette.ink).lineLimit(2).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var badge: some View {
        if let role = post.author.role?.label { Chip(text: role, tone: .primary).fixedSize() }
    }
}

/// The heart with its count, and the comments with theirs.
struct PostActions: View {
    let stats: PostStats
    let like: () -> Void
    let comments: (() -> Void)?

    var body: some View {
        HStack(spacing: 4) {
            Button(action: like) {
                Label {
                    Text(stats.likes, format: .number).font(.btLabel)
                } icon: {
                    Image(systemName: stats.liked ? "heart.fill" : "heart")
                        .foregroundStyle(stats.liked ? Palette.danger : Palette.ink)
                        .contentTransition(.symbolEffect(.replace))
                }
                .labelStyle(CountLabelStyle())
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.impact(weight: .light), trigger: stats.liked)
            .accessibilityLabel(stats.liked ? "Unlike" : "Like")
            .accessibilityValue(stats.likes == 1 ? "1 like" : "\(stats.likes) likes")
            .accessibilityIdentifier("like")

            if let comments {
                Button(action: comments) {
                    Label {
                        Text(stats.comments, format: .number).font(.btLabel)
                    } icon: {
                        Image(systemName: "bubble.right").foregroundStyle(Palette.ink)
                    }
                    .labelStyle(CountLabelStyle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Comments")
                .accessibilityValue(stats.comments == 1 ? "1 comment" : "\(stats.comments) comments")
                .accessibilityIdentifier("comments")
            } else {
                Label {
                    Text(stats.comments, format: .number).font(.btLabel)
                } icon: {
                    Image(systemName: "bubble.right").foregroundStyle(Palette.ink)
                }
                .labelStyle(CountLabelStyle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(stats.comments == 1 ? "1 comment" : "\(stats.comments) comments")
            }
            Spacer()
        }
        .padding(.horizontal, 8)
    }
}

/// Icon and count side by side, 44pt tall to tap.
private struct CountLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.font(.system(size: 22))
            configuration.title.foregroundStyle(Palette.ink)
        }
        .padding(.horizontal, 8)
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(.rect)
    }
}

// MARK: Photos and video

/// One picture, or several to swipe through with dots. Sized from the first
/// one's width and height, so the card doesn't jump as it loads.
struct MediaCarousel: View {
    let media: [FeedMedia]
    let caption: String?
    /// The post screen shows each picture whole; the feed fills its frame
    var whole = false
    @State private var page = 0
    @State private var playing: FeedMedia?

    var body: some View {
        if !media.isEmpty {
            let ratio = min(max(media.first?.aspectRatio ?? 4 / 3, 0.8), 1.9)
            Group {
                if media.count == 1, let only = media.first {
                    MediaTile(item: only, caption: caption, whole: whole, play: { playing = only })
                } else {
                    TabView(selection: $page) {
                        ForEach(Array(media.enumerated()), id: \.element.id) { index, item in
                            MediaTile(item: item, caption: caption, whole: whole, play: { playing = item }).tag(index)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .always))
                    .accessibilityLabel("\(media.count) photos and videos")
                    .accessibilityValue("\(page + 1) of \(media.count)")
                }
            }
            .aspectRatio(ratio, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .background(Palette.surface2)
            .clipped()
            .fullScreenCover(item: $playing) { item in VideoScreen(url: item.url) }
        }
    }
}

/// A photo (its smaller copy), or a video's poster with a play button.
struct MediaTile: View {
    let item: FeedMedia
    let caption: String?
    var whole = false
    let play: () -> Void

    var body: some View {
        if item.type == .video {
            Button(action: play) {
                ZStack {
                    picture
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 56))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .black.opacity(0.45))
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Play video")
            .accessibilityIdentifier("playVideo")
        } else {
            picture.accessibilityLabel(caption.map { "Photo: \($0)" } ?? "Photo")
        }
    }

    private var picture: some View {
        Color.clear.overlay {
            if let url = item.picture {
                AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.2))) { phase in
                    switch phase {
                    case .success(let image):
                        if whole { image.resizable().scaledToFit() } else { image.resizable().scaledToFill() }
                    case .failure: Image(systemName: "photo").font(.system(size: 32)).foregroundStyle(Palette.subtle)
                    default: ProgressView()
                    }
                }
            } else {
                Image(systemName: item.type == .video ? "video" : "photo").font(.system(size: 32)).foregroundStyle(Palette.subtle)
            }
        }
        .clipped()
        .contentShape(.rect)
    }
}

/// A video full screen, playing, with the system's controls and Done.
struct VideoScreen: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            if let player { VideoPlayer(player: player).ignoresSafeArea() }
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(.black.opacity(0.5), in: .circle)
            }
            .padding()
            .accessibilityLabel("Close video")
            .accessibilityIdentifier("closeVideo")
        }
        .onAppear {
            let player = AVPlayer(url: url)
            self.player = player
            player.play()
        }
        .onDisappear { player?.pause() }
    }
}

// MARK: Report and block

extension View {
    /// Why someone is reporting a post or comment, as Messages asks.
    func reportDialog(isPresented: Binding<Bool>, what: String, send: @escaping (ReportReason) async -> Void) -> some View {
        confirmationDialog("Why are you reporting this \(what)?", isPresented: isPresented, titleVisibility: .visible) {
            ForEach(ReportReason.allCases) { reason in
                Button(reason.label) { Task { await send(reason) } }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The team's coaches and BenchTalk will see your report.")
        }
    }

    /// After a report: offer to block its author too.
    func blockOffer(isPresented: Binding<Bool>, author: FeedAuthor, block: @escaping () async -> Void) -> some View {
        alert("Reported", isPresented: isPresented) {
            Button("Block \(author.firstName)", role: .destructive) { Task { await block() } }
            Button("Not now", role: .cancel) {}
        } message: {
            Text("Thanks for telling us. Block \(author.firstName) too? You won't see what they post, and they won't be told.")
        }
    }
}

/// What the next-page spinner watches: the list's last post and whether the feed is busy.
private struct PageTrigger: Equatable {
    let last: String?
    let busy: Bool
}

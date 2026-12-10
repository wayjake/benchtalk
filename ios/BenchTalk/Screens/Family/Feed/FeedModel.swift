import Foundation
import Observation

/// The family Feed tab: every team the person has kids on, newest first,
/// paged back as they scroll. Likes change on screen at once and are put
/// right by the server's answer.
@Observable
final class FeedModel {
    private(set) var posts: [FeedPost] = []
    private(set) var hasMore = false
    private(set) var loaded = false
    private(set) var loadError: String?
    private(set) var loading = false
    private(set) var loadingMore = false
    /// The last next-page request failed: the list shows Load more instead of asking again by itself
    private(set) var pageFailed = false
    /// The last like, delete or report that didn't work, shown until dismissed.
    var actionError: String?

    /// Posts whose like is on its way: another tap waits for the answer
    private(set) var liking: Set<String> = []

    private let app: AppModel
    /// 15 as on the web; UI tests pass `-feedPageSize 2` to see paging with the demo's five posts
    static var pageSize: Int {
        let asked = UserDefaults.standard.integer(forKey: "feedPageSize")
        return asked > 0 ? min(asked, 50) : 15
    }

    init(app: AppModel) { self.app = app }

    /// The newest page, on first show, pull to refresh and coming back to the
    /// app. Replaces what's loaded; a failure keeps what's on screen.
    func load() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            let page = try await app.call { () async throws(APIFailure) in try await app.api.feed(limit: Self.pageSize) }
            posts = page.posts
            hasMore = page.hasMore
            pageFailed = false
            loaded = true
            loadError = nil
        } catch {
            if !loaded { loadError = error.message }
        }
    }

    /// The next older page, when the last post comes on screen.
    func loadMore() async {
        guard hasMore, !loadingMore, !loading, let oldest = posts.last?.id else { return }
        loadingMore = true
        defer { loadingMore = false }
        do {
            let page = try await app.call { () async throws(APIFailure) in try await app.api.feed(before: oldest, limit: Self.pageSize) }
            // A refresh while this was on its way replaced the list: this page no longer follows it
            guard posts.last?.id == oldest else { return }
            let before = posts.count
            posts = Self.appending(page.posts, to: posts)
            // A page that adds nothing would have the spinner ask forever
            hasMore = page.hasMore && posts.count > before
            pageFailed = false
        } catch {
            pageFailed = true
        }
    }

    /// An older page added to the end, skipping any post already loaded (a
    /// post made while paging shifts the pages).
    nonisolated static func appending(_ older: [FeedPost], to loaded: [FeedPost]) -> [FeedPost] {
        let have = Set(loaded.map(\.id))
        return loaded + older.filter { !have.contains($0.id) }
    }

    /// The heart: shows the new count straight away, then the server's.
    func toggleLike(_ post: FeedPost) async {
        guard !liking.contains(post.id) else { return }
        liking.insert(post.id)
        defer { liking.remove(post.id) }
        let liked = !post.stats.liked
        replace(post.id) { $0.stats = Self.liking($0.stats, liked) }
        do {
            let detail = try await app.call { () async throws(APIFailure) in try await app.api.setLiked(post.id, liked) }
            update(detail.post)
        } catch {
            replace(post.id) { $0.stats = post.stats }
            if error.code == .notFound { posts.removeAll { $0.id == post.id } }
            actionError = error.message
        }
    }

    nonisolated static func liking(_ stats: PostStats, _ liked: Bool) -> PostStats {
        guard stats.liked != liked else { return stats }
        return PostStats(likes: max(0, stats.likes + (liked ? 1 : -1)), liked: liked, comments: stats.comments)
    }

    /// A post as the post screen last saw it (likes and comments changed there).
    func update(_ post: FeedPost) {
        replace(post.id) { $0 = post }
    }

    /// A post just made in the app goes on top, without waiting for a reload.
    func added(_ post: FeedPost) {
        posts.removeAll { $0.id == post.id }
        posts.insert(post, at: 0)
        loaded = true
    }

    func remove(_ postId: String) {
        posts.removeAll { $0.id == postId }
    }

    /// Someone just blocked (from a post screen): their posts go from the list too.
    func removePosts(by authorId: String) {
        posts.removeAll { $0.author.id == authorId }
    }

    func delete(_ post: FeedPost) async {
        do {
            try await app.call { () async throws(APIFailure) in try await app.api.deletePost(post.id) }
            remove(post.id)
        } catch {
            actionError = error.message
        }
    }

    func report(_ post: FeedPost, reason: ReportReason) async -> Bool {
        do {
            _ = try await app.call { () async throws(APIFailure) in try await app.api.report("post", post.id, reason: reason) }
            return true
        } catch {
            actionError = error.message
            return false
        }
    }

    /// Blocks the author: their posts go now, and the server leaves them out from here on.
    func block(_ author: FeedAuthor) async {
        do {
            try await app.call { () async throws(APIFailure) in try await app.api.setBlocked(author.id, true) }
            posts.removeAll { $0.author.id == author.id }
        } catch {
            actionError = error.message
        }
    }

    private func replace(_ id: String, _ change: (inout FeedPost) -> Void) {
        guard let index = posts.firstIndex(where: { $0.id == id }) else { return }
        change(&posts[index])
    }
}

/// One post with its comments, opened from the feed.
@Observable
final class PostModel {
    let postId: String
    private(set) var detail: PostDetail?
    private(set) var loadError: String?
    /// Deleted, blocked or gone from the team: the screen says so and the feed drops it
    private(set) var gone = false
    var draft = "" {
        didSet { if draft != oldValue, !sending { clientId = nil } }
    }
    private(set) var sending = false
    /// Comments being deleted
    private(set) var deleting: Set<String> = []
    var actionError: String?
    /// Kept while a comment is retried, so the server posts it once
    private var clientId: String?

    private let app: AppModel

    init(postId: String, app: AppModel) {
        self.postId = postId
        self.app = app
    }

    func load() async {
        do {
            detail = try await app.call { () async throws(APIFailure) in try await app.api.post(postId) }
            loadError = nil
        } catch {
            if error.code == .notFound { gone = true } else if detail == nil { loadError = error.message }
        }
    }

    var canSend: Bool { !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !sending }

    private var liking = false

    func toggleLike() async {
        guard let post = detail?.post, !liking else { return }
        liking = true
        defer { liking = false }
        await act { () async throws(APIFailure) in try await app.api.setLiked(post.id, !post.stats.liked) }
    }

    func send() async {
        let body = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty, !sending else { return }
        let key = clientId ?? UUID().uuidString.lowercased()
        clientId = key
        sending = true
        defer { sending = false }
        if await act({ () async throws(APIFailure) in try await app.api.comment(on: postId, body: body, clientId: key) }) {
            draft = ""
            clientId = nil
        }
    }

    func delete(_ comment: PostComment) async {
        deleting.insert(comment.id)
        defer { deleting.remove(comment.id) }
        await act { () async throws(APIFailure) in try await app.api.deleteComment(comment.id, on: postId) }
    }

    func deletePost() async -> Bool {
        do {
            try await app.call { () async throws(APIFailure) in try await app.api.deletePost(postId) }
            gone = true
            return true
        } catch {
            actionError = error.message
            return false
        }
    }

    func report(_ kind: String, _ targetId: String, reason: ReportReason) async -> Bool {
        do {
            _ = try await app.call { () async throws(APIFailure) in try await app.api.report(kind, targetId, reason: reason) }
            return true
        } catch {
            actionError = error.message
            return false
        }
    }

    /// Blocks someone from this post or a comment. True once blocked; the
    /// screen then goes back to the feed if it was the post's author, or
    /// reloads so their comments go.
    func block(_ author: FeedAuthor) async -> Bool {
        do {
            try await app.call { () async throws(APIFailure) in try await app.api.setBlocked(author.id, true) }
            if author.id != detail?.post.author.id { await load() }
            return true
        } catch {
            actionError = error.message
            return false
        }
    }

    @discardableResult
    private func act(_ call: () async throws(APIFailure) -> PostDetail) async -> Bool {
        do {
            detail = try await app.call(call)
            return true
        } catch {
            if error.code == .notFound { gone = true }
            actionError = error.message
            return false
        }
    }
}

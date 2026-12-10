import Foundation

// The team feed (GET /api/v1/feed and /feed/posts/..., docs/api/v1/README.md
// → Feed). The server sends counts, labels and who can delete or report; the
// app shows what it's told.

nonisolated struct FeedPage: Decodable, Sendable, Equatable {
    let posts: [FeedPost]
    let hasMore: Bool

    private enum CodingKeys: String, CodingKey { case posts, hasMore }

    init(posts: [FeedPost], hasMore: Bool) {
        self.posts = posts
        self.hasMore = hasMore
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        posts = try container.decodeIfPresent(Lossy<FeedPost>.self, forKey: .posts)?.items ?? []
        hasMore = try container.decodeIfPresent(Bool.self, forKey: .hasMore) ?? false
    }
}

nonisolated struct FeedAuthor: Decodable, Sendable, Equatable {
    let id: String
    let name: String
    let role: StaffRole?

    var firstName: String { name.split(separator: " ").first.map(String.init) ?? name }
}

nonisolated struct PostStats: Decodable, Sendable, Equatable {
    var likes: Int
    var liked: Bool
    var comments: Int
}

nonisolated struct FeedMedia: Decodable, Sendable, Equatable, Identifiable {
    enum Kind: String, UnknownCaseDecodable {
        case image, video, unknown
    }

    let id: String
    let type: Kind
    /// The original: play it for a video; for a photo only when there's no smaller copy
    let url: URL
    /// A photo's 1280px copy, or a video's poster
    let displayUrl: URL?
    let width: Int?
    let height: Int?

    private enum CodingKeys: String, CodingKey { case id, type, url, displayUrl, width, height }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        type = try container.decodeIfPresent(Kind.self, forKey: .type) ?? .unknown
        guard let url = Self.web(try container.decodeIfPresent(String.self, forKey: .url)) else {
            throw DecodingError.dataCorruptedError(forKey: .url, in: container, debugDescription: "Not an http(s) address")
        }
        self.url = url
        displayUrl = Self.web(try? container.decodeIfPresent(String.self, forKey: .displayUrl))
        width = try? container.decodeIfPresent(Int.self, forKey: .width)
        height = try? container.decodeIfPresent(Int.self, forKey: .height)
    }

    /// Only absolute http(s) addresses load; anything else is left out
    private static func web(_ text: String?) -> URL? {
        guard let text, let url = URL(string: text), ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host != nil else { return nil }
        return url
    }

    /// What a photo shows, or a video's poster
    var picture: URL? { displayUrl ?? (type == .image ? url : nil) }

    /// Width over height when known, so the space is kept before it loads
    var aspectRatio: CGFloat? {
        guard let width, let height, width > 0, height > 0 else { return nil }
        return CGFloat(width) / CGFloat(height)
    }
}

nonisolated struct FeedPost: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let teamId: String
    /// Only when the person sees more than one team's posts
    let teamName: String?
    let caption: String?
    let createdAt: Date
    let author: FeedAuthor
    let mine: Bool
    let media: [FeedMedia]
    var stats: PostStats
    let canDelete: Bool
    let canReport: Bool

    private enum CodingKeys: String, CodingKey {
        case id, teamId, teamName, caption, createdAt, author, mine, media, stats, canDelete, canReport
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        teamId = try container.decodeIfPresent(String.self, forKey: .teamId) ?? ""
        teamName = (try? container.decodeIfPresent(String.self, forKey: .teamName)).flatMap { $0?.isEmpty == false ? $0 : nil }
        caption = (try? container.decodeIfPresent(String.self, forKey: .caption)).flatMap { $0?.isEmpty == false ? $0 : nil }
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        author = try container.decode(FeedAuthor.self, forKey: .author)
        mine = try container.decodeIfPresent(Bool.self, forKey: .mine) ?? false
        // A video this version can't play is still shown by its poster; unknown kinds are left out
        media = (try container.decodeIfPresent(Lossy<FeedMedia>.self, forKey: .media)?.items ?? []).filter { $0.type != .unknown }
        stats = try container.decodeIfPresent(PostStats.self, forKey: .stats) ?? PostStats(likes: 0, liked: false, comments: 0)
        canDelete = try container.decodeIfPresent(Bool.self, forKey: .canDelete) ?? false
        canReport = try container.decodeIfPresent(Bool.self, forKey: .canReport) ?? false
    }
}

nonisolated struct PostComment: Decodable, Sendable, Equatable, Identifiable {
    let id: String
    let clientId: String
    let body: String
    let createdAt: Date
    let author: FeedAuthor
    let mine: Bool
    let canDelete: Bool
    let canReport: Bool

    private enum CodingKeys: String, CodingKey { case id, clientId, body, createdAt, author, mine, canDelete, canReport }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        clientId = try container.decodeIfPresent(String.self, forKey: .clientId) ?? id
        body = try container.decode(String.self, forKey: .body)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        author = try container.decode(FeedAuthor.self, forKey: .author)
        mine = try container.decodeIfPresent(Bool.self, forKey: .mine) ?? false
        canDelete = try container.decodeIfPresent(Bool.self, forKey: .canDelete) ?? false
        canReport = try container.decodeIfPresent(Bool.self, forKey: .canReport) ?? false
    }
}

nonisolated struct PostDetail: Decodable, Sendable, Equatable {
    let post: FeedPost
    let comments: [PostComment]
    /// "Jordan, Maria and 3 others", or nil when nobody has
    let likedBy: String?

    private enum CodingKeys: String, CodingKey { case post, comments, likedBy }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        post = try container.decode(FeedPost.self, forKey: .post)
        comments = try container.decodeIfPresent(Lossy<PostComment>.self, forKey: .comments)?.items ?? []
        likedBy = (try? container.decodeIfPresent(String.self, forKey: .likedBy)).flatMap { $0?.isEmpty == false ? $0 : nil }
    }
}

nonisolated struct CommentBody: Encodable, Sendable {
    let clientId: String
    let body: String
}

// MARK: Posting (feed.post)

/// One file to upload, as POST /feed/uploads takes it.
nonisolated struct UploadFile: Encodable, Sendable, Equatable {
    let name: String
    let size: Int
    let type: String
}

/// Where one file goes: the app sends it there itself, multipart, the file
/// in the part named `field`, with every header in `headers`.
nonisolated struct UploadTarget: Decodable, Sendable, Equatable {
    let key: String
    let url: URL
    let method: String
    let field: String
    let headers: [String: String]
}

nonisolated struct UploadTargets: Decodable, Sendable {
    let uploads: [UploadTarget]
}

/// One picked file in POST /feed/posts: its key, and its smaller copies'
/// keys and size when making them worked.
nonisolated struct PublishFile: Encodable, Sendable, Equatable {
    let key: String
    let displayKey: String?
    let thumbKey: String?
    let width: Int?
    let height: Int?
}

nonisolated struct PublishBody: Encodable, Sendable {
    let teamId: String
    let caption: String?
    let files: [PublishFile]
}

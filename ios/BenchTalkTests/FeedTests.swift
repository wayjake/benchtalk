import XCTest
@testable import BenchTalk

/// The feed fixtures, paging, likes, and leaving out what can't be shown.
final class FeedTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json", subdirectory: "fixtures"))
        return try Data(contentsOf: url)
    }

    func testTheDemoFeed() throws {
        let page = try JSONDecoder.api.decode(FeedPage.self, from: fixture("feed"))
        XCTAssertEqual(page.posts.count, 5)
        XCTAssertFalse(page.hasMore)

        let video = try XCTUnwrap(page.posts.first)
        XCTAssertEqual(video.author.name, "Jordan Kim")
        XCTAssertEqual(video.media.map(\.type), [.video])
        XCTAssertEqual(video.media.first?.url.lastPathComponent, "feed-video.mp4", "A video plays its original")
        XCTAssertEqual(video.media.first?.picture?.lastPathComponent, "feed-video-poster.jpg", "and shows its poster")

        let coach = try XCTUnwrap(page.posts.first { $0.author.role == .coach })
        XCTAssertEqual(coach.author.role?.label, "Coach")
        XCTAssertNil(coach.teamName, "One team: no team name")

        let twoPhotos = try XCTUnwrap(page.posts.last)
        XCTAssertEqual(twoPhotos.media.count, 2)
        XCTAssertEqual(twoPhotos.media.first?.aspectRatio ?? 0, 4 / 3, accuracy: 0.001)
        XCTAssertTrue(page.posts.allSatisfy { !$0.mine && $0.canReport && !$0.canDelete }, "Maria posted none of them")
    }

    func testOnePostWithItsComments() throws {
        let detail = try JSONDecoder.api.decode(PostDetail.self, from: fixture("feed-post"))
        XCTAssertEqual(detail.post.author.name, "Lin Chen")
        XCTAssertEqual(detail.post.stats.comments, detail.comments.count)
        XCTAssertEqual(detail.comments.map(\.body), ["What a strike!", "Textbook finish. We worked on that all week."])
        XCTAssertEqual(detail.comments.last?.author.role, .coach)
        XCTAssertNotNil(detail.likedBy)
    }

    func testOnlyWebAddressesLoad() throws {
        let json = """
        {"posts":[{"id":"p1","createdAt":"2026-11-28 19:30:00","author":{"id":"a","name":"Lin Chen","role":"referee"},
          "media":[{"id":"m1","type":"image","url":"javascript:alert(1)"},
                   {"id":"m2","type":"image","url":"https://utfs.io/f/a","displayUrl":"file:///etc/passwd"},
                   {"id":"m3","type":"hologram","url":"https://utfs.io/f/b"}],
          "stats":{"likes":1,"liked":false,"comments":0}}],"hasMore":true,"somethingNew":1}
        """
        let page = try JSONDecoder.api.decode(FeedPage.self, from: Data(json.utf8))
        let post = try XCTUnwrap(page.posts.first)
        XCTAssertEqual(post.media.map(\.id), ["m2"], "A bad address and an unknown kind are left out, not the post")
        XCTAssertNil(post.media.first?.displayUrl)
        XCTAssertEqual(post.media.first?.picture?.absoluteString, "https://utfs.io/f/a", "A photo with no smaller copy shows the original")
        XCTAssertEqual(post.author.role, .unknown)
        XCTAssertNil(post.author.role?.label)
        XCTAssertNil(post.caption)
        XCTAssertFalse(post.canReport, "Missing means no")
    }

    func testPagingSkipsPostsAlreadyLoaded() throws {
        let page = try JSONDecoder.api.decode(FeedPage.self, from: fixture("feed"))
        let first = Array(page.posts.prefix(3)), older = Array(page.posts.suffix(3))
        let merged = FeedModel.appending(older, to: first)
        XCTAssertEqual(merged.map(\.id), page.posts.map(\.id), "The overlapping post shows once, in order")
        XCTAssertEqual(FeedModel.appending([], to: first).map(\.id), first.map(\.id))
    }

    func testLikingCountsOnce() {
        let none = PostStats(likes: 2, liked: false, comments: 1)
        XCTAssertEqual(FeedModel.liking(none, true), PostStats(likes: 3, liked: true, comments: 1))
        XCTAssertEqual(FeedModel.liking(FeedModel.liking(none, true), true).likes, 3, "Liking twice is one like")
        XCTAssertEqual(FeedModel.liking(PostStats(likes: 0, liked: true, comments: 0), false).likes, 0)
        XCTAssertEqual(FeedModel.liking(none, false), none)
    }

    func testCommentsAreCappedAsTheServerCounts() {
        XCTAssertEqual(PostView.capped("Go Zoe!"), "Go Zoe!")
        let emoji = String(repeating: "⚽️", count: 600) // 2 UTF-16 units each: the ball and a variation selector
        let capped = PostView.capped(emoji)
        XCTAssertLessThanOrEqual(capped.utf16.count, 1000)
        XCTAssertTrue(emoji.hasPrefix(capped), "Cut between characters, never inside one")
        XCTAssertGreaterThan(capped.utf16.count, 995)
        XCTAssertEqual(PostView.capped(String(repeating: "a", count: 1200)).count, 1000)
        XCTAssertEqual(PostView.capped(String(repeating: "⚽️", count: 300), to: 500).utf16.count, 500, "A caption's 500, counted the same way")
    }
}

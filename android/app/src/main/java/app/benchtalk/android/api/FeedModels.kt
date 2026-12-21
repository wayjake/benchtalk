package app.benchtalk.android.api

import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

// The team feed (feed.view, feed.post): docs/api/v1/README.md, "Feed"

@Serializable
data class FeedPage(@Serializable(with = PostList::class) val posts: List<Post> = emptyList(), val hasMore: Boolean = false)

@Serializable
data class Post(
    val id: String,
    val teamId: String,
    /** Only when they see more than one team */
    val teamName: String? = null,
    val caption: String? = null,
    val createdAt: String? = null,
    val author: Author = Author(),
    val mine: Boolean = false,
    @Serializable(with = MediaList::class) val media: List<Media> = emptyList(),
    val stats: Stats = Stats(),
    val canDelete: Boolean = false,
    val canReport: Boolean = false,
) {
    @Serializable
    data class Stats(val likes: Int = 0, val liked: Boolean = false, val comments: Int = 0)
}

@Serializable
data class Author(val id: String? = null, val name: String = "", val role: StaffRole? = null) {
    val firstName: String get() = name.trim().split(' ').firstOrNull()?.takeIf { it.isNotEmpty() } ?: name
}

@Serializable
data class Media(
    val id: String,
    val type: Type = Type.Unknown,
    /** The original: play it for a video; for a photo only when there's no displayUrl */
    val url: String,
    /** A photo's 1280px copy, or a video's poster */
    val displayUrl: String? = null,
    val width: Int? = null,
    val height: Int? = null,
) {
    @Serializable
    enum class Type {
        @SerialName("image") Image,
        @SerialName("video") Video,
        Unknown,
    }

    /** What to draw: the copy when there is one; a video without a poster has nothing to draw */
    val picture: String? get() = displayUrl ?: if (type == Type.Image) url else null

    /** Width over height, from the copy's size; square when unknown. */
    val aspect: Float get() {
        val w = width ?: return 1f
        val h = height ?: return 1f
        return if (w > 0 && h > 0) (w.toFloat() / h).coerceIn(0.5f, 2f) else 1f
    }
}

@Serializable
data class PostDetail(
    val post: Post,
    @Serializable(with = CommentList::class) val comments: List<Comment> = emptyList(),
    val likedBy: String? = null,
)

@Serializable
data class Comment(
    val id: String,
    val clientId: String? = null,
    val body: String,
    val createdAt: String? = null,
    val author: Author = Author(),
    val mine: Boolean = false,
    val canDelete: Boolean = false,
    val canReport: Boolean = false,
)

@Serializable
data class UploadSlots(@Serializable(with = UploadSlotList::class) val uploads: List<UploadSlot> = emptyList())

/** Where to send one file: straight to the file host, not BenchTalk. */
@Serializable
data class UploadSlot(
    val key: String,
    val url: String,
    val method: String = "PUT",
    val field: String = "file",
    val headers: Map<String, String> = emptyMap(),
)

/** A file asked for in POST /feed/uploads */
data class UploadAsk(val name: String, val size: Long, val type: String)

/** One picked file, uploaded, for POST /feed/posts */
data class PostFile(val key: String, val displayKey: String? = null, val thumbKey: String? = null, val width: Int? = null, val height: Int? = null)

object PostList : KSerializer<List<Post>> by LossyListSerializer(Post.serializer())
object MediaList : KSerializer<List<Media>> by LossyListSerializer(Media.serializer())
object CommentList : KSerializer<List<Comment>> by LossyListSerializer(Comment.serializer())
object UploadSlotList : KSerializer<List<UploadSlot>> by LossyListSerializer(UploadSlot.serializer())

suspend fun ApiClient.feed(before: String? = null, limit: Int = 15): FeedPage = send(
    "feed",
    FeedPage.serializer(),
    signedIn = true,
    query = buildMap {
        put("limit", limit.toString())
        if (before != null) put("before", before)
    },
)

suspend fun ApiClient.post(postId: String): PostDetail = send("feed/posts/$postId", PostDetail.serializer(), signedIn = true)

/** Sets the like to the value sent, so a retry can't undo it. */
suspend fun ApiClient.setLiked(postId: String, liked: Boolean): PostDetail =
    send("feed/posts/$postId/like", PostDetail.serializer(), method = "PUT", body = buildJsonObject { put("liked", liked) }, signedIn = true)

/** [clientId] is made once per comment and kept across retries: a retry posts once. */
suspend fun ApiClient.comment(postId: String, clientId: String, body: String): PostDetail = send(
    "feed/posts/$postId/comments",
    PostDetail.serializer(),
    method = "POST",
    body = buildJsonObject { put("clientId", clientId); put("body", body) },
    signedIn = true,
)

suspend fun ApiClient.deleteComment(postId: String, commentId: String): PostDetail =
    send("feed/posts/$postId/comments/$commentId", PostDetail.serializer(), method = "DELETE", signedIn = true)

suspend fun ApiClient.deletePost(postId: String) {
    send<Unit>("feed/posts/$postId", null, method = "DELETE", signedIn = true)
}

suspend fun ApiClient.askForUploads(teamId: String, files: List<UploadAsk>): UploadSlots = send(
    "feed/uploads",
    UploadSlots.serializer(),
    method = "POST",
    body = buildJsonObject {
        put("teamId", teamId)
        put("files", JsonArray(files.map { JsonObject(mapOf("name" to JsonPrimitive(it.name), "size" to JsonPrimitive(it.size), "type" to JsonPrimitive(it.type))) }))
    },
    signedIn = true,
)

suspend fun ApiClient.discardUploads(keys: List<String>) {
    send<Unit>("feed/uploads/discard", null, method = "POST", body = buildJsonObject { put("keys", JsonArray(keys.map(::JsonPrimitive))) }, signedIn = true)
}

suspend fun ApiClient.publish(teamId: String, caption: String?, files: List<PostFile>): PostDetail = send(
    "feed/posts",
    PostDetail.serializer(),
    method = "POST",
    body = buildJsonObject {
        put("teamId", teamId)
        if (!caption.isNullOrBlank()) put("caption", caption.trim())
        put("files", JsonArray(files.map { file ->
            buildJsonObject {
                put("key", file.key)
                file.displayKey?.let { put("displayKey", it) }
                file.thumbKey?.let { put("thumbKey", it) }
                file.width?.let { put("width", it) }
                file.height?.let { put("height", it) }
            }
        }))
    },
    signedIn = true,
)

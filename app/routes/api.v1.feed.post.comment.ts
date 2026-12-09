import { apiError, apiRoute, requireApiUser } from "~/utils/api.server";
import { postDetail } from "~/utils/feed-api.server";
import { runPostAction } from "~/utils/feed.server";
import { parseId } from "~/utils/ids";

// DELETE /api/v1/feed/posts/:postId/comments/:commentId -> 200
// { post, comments, likedBy }. Their own comment, or any on a team they're
// staff on (canDelete); one already gone is fine.
export const loader = apiRoute("feed.post.comment", async () => apiError(405, "method_not_allowed", "Use DELETE."), { allowOutdated: true });

export const action = apiRoute("feed.post.comment.delete", async ({ request, params, client }) => {
  if (request.method !== "DELETE") return apiError(405, "method_not_allowed", "Use DELETE.");
  const user = await requireApiUser(request, client);
  const postId = parseId(params.postId);
  const commentId = parseId(params.commentId);
  if (!postId || !commentId) return apiError(404, "not_found", "This post was deleted.");
  const result = await runPostAction(user, postId, { intent: "deleteComment", commentId });
  if (!result.ok) return apiError(result.status, result.status === 404 ? "not_found" : "forbidden", result.message);
  const detail = await postDetail(request, user.id, postId);
  return detail ? Response.json(detail) : apiError(404, "not_found", "This post was deleted.");
});

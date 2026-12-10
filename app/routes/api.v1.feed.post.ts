import { apiError, apiRoute, requireApiUser } from "~/utils/api.server";
import { postDetail } from "~/utils/feed-api.server";
import { runPostAction } from "~/utils/feed.server";
import { parseId } from "~/utils/ids";

const gone = () => apiError(404, "not_found", "This post was deleted.");

// GET /api/v1/feed/posts/:postId -> 200 { post, comments, likedBy }. 404 when
// it's deleted, its author is blocked, or it's on a team they aren't on.
export const loader = apiRoute("feed.post", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const postId = parseId(params.postId);
  const detail = postId ? await postDetail(request, user.id, postId) : null;
  return detail ? Response.json(detail) : gone();
});

// DELETE /api/v1/feed/posts/:postId -> 204. Their own post, or any post on a
// team they're staff on (canDelete). Its files go too.
export const action = apiRoute("feed.post.delete", async ({ request, params, client }) => {
  if (request.method !== "DELETE") return apiError(405, "method_not_allowed", "Use DELETE.");
  const user = await requireApiUser(request, client);
  const postId = parseId(params.postId);
  if (!postId) return gone();
  const result = await runPostAction(user, postId, { intent: "delete" });
  if (!result.ok) return apiError(result.status, result.status === 404 ? "not_found" : "forbidden", result.message);
  return new Response(null, { status: 204 });
});

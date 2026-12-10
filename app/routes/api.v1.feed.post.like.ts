import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiUser } from "~/utils/api.server";
import { postDetail } from "~/utils/feed-api.server";
import { runPostAction } from "~/utils/feed.server";
import { parseId } from "~/utils/ids";

// PUT /api/v1/feed/posts/:postId/like { liked } -> 200 { post, comments, likedBy }.
// Sets the like to the value sent (never a toggle), so a retry can't undo it.
const Body = z.object({ liked: z.boolean() });

export const loader = apiRoute("feed.post.like", async () => apiError(405, "method_not_allowed", "Use PUT."), { allowOutdated: true });

export const action = apiRoute("feed.post.like.set", async ({ request, params, client }) => {
  if (request.method !== "PUT") return apiError(405, "method_not_allowed", "Use PUT.");
  const user = await requireApiUser(request, client);
  const b = await readBody(request, Body);
  const postId = parseId(params.postId);
  const result = postId ? await runPostAction(user, postId, { intent: "like", liked: b.liked }) : null;
  if (!result || !result.ok) return apiError(404, "not_found", "This post was deleted.");
  const detail = await postDetail(request, user.id, postId!);
  return detail ? Response.json(detail) : apiError(404, "not_found", "This post was deleted.");
});

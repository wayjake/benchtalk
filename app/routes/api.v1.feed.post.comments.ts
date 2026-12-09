import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiUser } from "~/utils/api.server";
import { postDetail } from "~/utils/feed-api.server";
import { runPostAction } from "~/utils/feed.server";
import { MAX_COMMENT } from "~/utils/feed";
import { parseId } from "~/utils/ids";

// POST /api/v1/feed/posts/:postId/comments { clientId, body } -> 201
// { post, comments, likedBy }. clientId is a UUID made once per comment and
// kept across retries, so a retry posts once. The post's author gets a push.
const Body = z.object({
  clientId: z.string().uuid(),
  body: z.string().trim().min(1, "Write a comment first.").max(MAX_COMMENT),
});

export const loader = apiRoute("feed.post.comments", async () => apiError(405, "method_not_allowed", "Use POST."), { allowOutdated: true });

export const action = apiRoute("feed.post.comment", async ({ request, params, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  const b = await readBody(request, Body);
  const postId = parseId(params.postId);
  if (!postId) return apiError(404, "not_found", "This post was deleted.");
  const result = await runPostAction(user, postId, { intent: "comment", clientId: b.clientId.toLowerCase(), body: b.body });
  if (!result.ok) return apiError(result.status, result.status === 404 ? "not_found" : result.status === 403 ? "forbidden" : "bad_request", result.message);
  const detail = await postDetail(request, user.id, postId);
  return detail ? Response.json(detail, { status: 201 }) : apiError(404, "not_found", "This post was deleted.");
});

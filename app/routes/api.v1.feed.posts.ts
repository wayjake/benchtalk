import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiUser } from "~/utils/api.server";
import { postDetail } from "~/utils/feed-api.server";
import { runPublish } from "~/utils/feed.server";
import { MAX_CAPTION, MAX_FILES } from "~/utils/feed";
import { parseId } from "~/utils/ids";

// POST /api/v1/feed/posts { teamId, caption?, files: [{ key, displayKey?,
// thumbKey?, width?, height? }] } -> 201 { post, comments, likedBy }.
// Every key is one of the caller's uploads (POST /feed/uploads) for that team.
// displayKey and thumbKey are the 1280px and 400px JPEGs (for a video, of its
// first frame), and width/height the 1280px copy's size; leave them out if
// making them failed. A retry after it went through returns the same post.
// The team gets the usual push.
const key = z.string().min(1).max(200);
const Body = z.object({
  teamId: z.string(),
  caption: z.string().trim().max(MAX_CAPTION).optional(),
  files: z
    .array(
      z.object({
        key,
        displayKey: key.optional(),
        thumbKey: key.optional(),
        width: z.number().int().min(1).max(20_000).optional(),
        height: z.number().int().min(1).max(20_000).optional(),
      })
    )
    .min(1)
    .max(MAX_FILES),
});

export const loader = apiRoute("feed.posts", async () => apiError(405, "method_not_allowed", "Use POST."), { allowOutdated: true });

export const action = apiRoute("feed.posts", async ({ request, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  const b = await readBody(request, Body);
  const teamId = parseId(b.teamId);
  if (!teamId) return apiError(403, "forbidden", "You're not on that team.");
  const result = await runPublish(user, { teamId, caption: b.caption || null, files: b.files });
  if (!result.ok) {
    const code = result.status === 403 ? "forbidden" : result.status === 409 ? "conflict" : "bad_request";
    return apiError(result.status, code, result.message);
  }
  const detail = await postDetail(request, user.id, result.postId);
  return detail ? Response.json(detail, { status: 201 }) : apiError(404, "not_found", "This post was deleted.");
});

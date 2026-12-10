import { z } from "zod";
import { apiError, apiRoute, requireApiUser } from "~/utils/api.server";
import { familyFeedJson } from "~/utils/feed-api.server";

// GET /api/v1/feed?before=<postId>&limit=15 -> 200 { posts, hasMore }: every
// team the person has kids on, newest first, as the family app's Feed. Someone
// with no kids gets an empty list. Page back with `before` set to the oldest
// post's id. Posts by people they blocked are left out.
const Query = z.object({
  before: z.string().uuid().optional(),
  limit: z.coerce.number().int().min(1).max(50).optional(),
});

export const loader = apiRoute("feed", async ({ request, client }) => {
  const user = await requireApiUser(request, client);
  const q = Query.safeParse(Object.fromEntries(new URL(request.url).searchParams));
  if (!q.success) return apiError(400, "bad_request", "Check before and limit.");
  return Response.json(await familyFeedJson(request, user.id, q.data));
});

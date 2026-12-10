import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiUser } from "~/utils/api.server";
import { discardUploads } from "~/utils/feed.server";
import { MAX_FILES } from "~/utils/feed";

// POST /api/v1/feed/uploads/discard { keys } -> 204. Files the caller uploaded
// and then took out of the post, or the whole post given up: their drafts and
// the files themselves go. Keys that aren't the caller's drafts are ignored.
// (Anything left behind is swept after a day anyway.)
const Body = z.object({ keys: z.array(z.string().min(1).max(200)).min(1).max(MAX_FILES * 3) });

export const loader = apiRoute("feed.uploads.discard", async () => apiError(405, "method_not_allowed", "Use POST."), { allowOutdated: true });

export const action = apiRoute("feed.uploads.discard", async ({ request, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  const b = await readBody(request, Body);
  await discardUploads(user.id, b.keys);
  return new Response(null, { status: 204 });
});

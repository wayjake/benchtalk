import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiUser } from "~/utils/api.server";
import { blockUser, listBlocked, unblockUser } from "~/utils/moderation.server";

// Blocking (App Review 1.2, Google Play UGC policy). The blocker stops seeing
// the other person's messages, posts and comments and gets no pushes from
// them; neither can start a private thread or group with the other. Nothing
// tells the blocked person.
//
// GET  /api/v1/blocks -> { blocked: [{ id, name, blockedAt }] } for Settings
// POST /api/v1/blocks { userId, blocked: true | false } -> 204
export const loader = apiRoute("blocks.list", async ({ request, client }) => {
  const user = await requireApiUser(request, client);
  return Response.json({ blocked: await listBlocked(user.id) });
});

const Body = z.object({ userId: z.string().uuid(), blocked: z.boolean() });

export const action = apiRoute("blocks.set", async ({ request, client }) => {
  const user = await requireApiUser(request, client);
  const b = await readBody(request, Body);
  if (b.blocked) {
    if (!(await blockUser(user.id, b.userId))) return apiError(404, "not_found", "That person can't be blocked.");
  } else {
    await unblockUser(user.id, b.userId);
  }
  return new Response(null, { status: 204 });
});

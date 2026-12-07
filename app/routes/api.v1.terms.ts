import { eq } from "drizzle-orm";
import { z } from "zod";
import { db, users } from "~/db";
import { apiError, apiRoute, postOnly, readBody, requireApiUser } from "~/utils/api.server";
import { TERMS_VERSION } from "~/utils/moderation";

// POST /api/v1/terms { version } -> 204. Records that the person agreed to the
// terms in force (/terms), which Google Play requires before anyone posts in
// chat or the feed. /me says whether they have (terms.accepted); the app asks
// before the first post, and again when the version changes.
const Body = z.object({ version: z.string().max(20) });

export const loader = postOnly("terms");

export const action = apiRoute("terms", async ({ request, client }) => {
  const user = await requireApiUser(request, client);
  const { version } = await readBody(request, Body);
  if (version !== TERMS_VERSION) return apiError(400, "bad_request", "Those terms have changed. Reload them and try again.");
  await db.update(users).set({ termsAccepted: TERMS_VERSION }).where(eq(users.id, user.id));
  return new Response(null, { status: 204 });
});

import { z } from "zod";
import { eq } from "drizzle-orm";
import { db, users } from "~/db";
import { completeMagicLink } from "~/utils/magic-link.server";
import { apiError, apiRoute, issueToken, postOnly, readBody, userJson } from "~/utils/api.server";

// POST /api/v1/auth/link { token, deviceName? } -> a token, like the code's
// verify. The token is the last part of a sign-in link asked for in the app
// (/app/sign-in/<token>), which the app opens as a Universal Link. The same
// check as the web's link (completeMagicLink): once, within 20 minutes, the
// first sign-in makes the parent account and links every kid whose contacts
// list this email. Only a person's tap in Mail opens the app, so there's no
// confirm step for mail scanners here; the web's page keeps its button.
const Body = z.object({
  token: z.string().trim().min(10).max(200),
  deviceName: z.string().max(100).optional(),
});

export const loader = postOnly("auth.link");

export const action = apiRoute("auth.link", async ({ request, client }) => {
  const { token, deviceName } = await readBody(request, Body);
  const signedIn = await completeMagicLink(token);
  if (!signedIn) return apiError(400, "code_invalid", "This sign-in link has expired or was already used. Send a new code.");

  const [user] = await db.select({ id: users.id, email: users.email, name: users.name }).from(users).where(eq(users.id, signedIn.id)).limit(1);
  const issued = await issueToken(user.id, client, deviceName ?? null);
  return Response.json({ token: issued.token, expiresAt: issued.expiresAt, user: userJson(user) });
});

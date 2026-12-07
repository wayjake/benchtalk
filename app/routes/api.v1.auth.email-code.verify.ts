import { z } from "zod";
import { eq } from "drizzle-orm";
import { db, users } from "~/db";
import { completeMagicCode } from "~/utils/magic-link.server";
import { apiError, apiRoute, issueToken, postOnly, readBody, userJson } from "~/utils/api.server";

// POST /api/v1/auth/email-code/verify { email, code, deviceName? } -> a token.
// The same check as the web's code step (completeMagicCode): five wrong codes
// burn it, and the first sign-in makes the parent account and links every kid
// whose contacts list this email.
const Body = z.object({
  email: z.string().trim().min(3).max(320),
  code: z.string().trim().min(1).max(20),
  deviceName: z.string().max(100).optional(),
});

export const loader = postOnly("auth.email-code.verify");

export const action = apiRoute("auth.email-code.verify", async ({ request, client }) => {
  const { email, code, deviceName } = await readBody(request, Body);
  const result = await completeMagicCode(email, code);
  if (!result.ok) return apiError(400, "code_invalid", result.error);

  const [user] = await db.select({ id: users.id, email: users.email, name: users.name }).from(users).where(eq(users.id, result.user.id)).limit(1);
  const { token, expiresAt } = await issueToken(user.id, client, deviceName ?? null);
  return Response.json({ token, expiresAt, user: userJson(user) });
});

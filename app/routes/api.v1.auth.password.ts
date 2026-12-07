import { z } from "zod";
import { authenticateUser } from "~/utils/auth.server";
import { normalizeEmail } from "~/utils/invites.server";
import { refOf } from "~/utils/log.server";
import {
  apiError,
  apiRoute,
  clearPasswordFailures,
  issueToken,
  passwordLocked,
  postOnly,
  readBody,
  recordPasswordFailure,
  userJson,
} from "~/utils/api.server";

// POST /api/v1/auth/password { email, password, deviceName? } -> a token for this device.
// Coaches mostly; anyone with a password can use it. Ten wrong passwords in 15
// minutes lock that email out of this route for the rest of the window.
const Body = z.object({
  email: z.string().trim().min(3).max(320),
  password: z.string().min(1).max(200),
  deviceName: z.string().max(100).optional(),
});

export const loader = postOnly("auth.password");

export const action = apiRoute("auth.password", async ({ request, client }) => {
  const { email: raw, password, deviceName } = await readBody(request, Body);
  const email = normalizeEmail(raw);
  const ref = refOf(email)!;

  if (await passwordLocked(ref)) {
    return apiError(429, "too_many_attempts", "Too many wrong passwords. Try again in 15 minutes.");
  }
  const user = await authenticateUser(email, password);
  if (!user) {
    await recordPasswordFailure(ref);
    return apiError(401, "invalid_credentials", "That email and password don't match.");
  }
  await clearPasswordFailures(ref);

  const { token, expiresAt } = await issueToken(user.id, client, deviceName ?? null);
  return Response.json({ token, expiresAt, user: userJson(user) });
});

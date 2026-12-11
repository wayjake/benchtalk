import { z } from "zod";
import { requestMagicLink } from "~/utils/magic-link.server";
import { apiRoute, postOnly, readBody } from "~/utils/api.server";

// POST /api/v1/auth/email-code { email } -> 202. Emails a 6-digit code and a
// sign-in link that opens the app (/app/sign-in/<token>, POST /auth/link) when
// the email belongs to a family on a roster.
// Answers the same either way, so it can't be used to look people up. Outside
// production with email not set up, devCode and devLink carry the code and the
// link for testing.
const Body = z.object({ email: z.string().trim().min(3).max(320) });

export const loader = postOnly("auth.email-code");

export const action = apiRoute("auth.email-code", async ({ request }) => {
  const { email } = await readBody(request, Body);
  const { devCode, devLink } = await requestMagicLink(request, email, "app");
  return Response.json({ sent: true, ...(devCode ? { devCode } : {}), ...(devLink ? { devLink } : {}) }, { status: 202 });
});

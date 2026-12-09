import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiUser } from "~/utils/api.server";
import { accountJson } from "~/utils/account-api.server";
import { setNotifyPref } from "~/utils/push.server";
import { isSwitchable } from "~/utils/notify";

// PUT /api/v1/account/notifications { kind, channel, on } -> the account, as
// GET /api/v1/account. Turns one kind of notification on or off for every
// device and (channel "email") for email. Account-wide, like the web's
// switches. A locked kind, or email for a kind that can't come by email, is a 400.
export const loader = apiRoute("account.notifications", async () => apiError(405, "method_not_allowed", "Use PUT."), { allowOutdated: true });

const Body = z.object({ kind: z.string().max(40), channel: z.enum(["push", "email"]).default("push"), on: z.boolean() });

export const action = apiRoute("account.notifications.set", async ({ request, client }) => {
  if (request.method !== "PUT") return apiError(405, "method_not_allowed", "Use PUT.");
  const user = await requireApiUser(request, client);
  const { kind, channel, on } = await readBody(request, Body);
  if (!isSwitchable(kind, channel)) return apiError(400, "bad_request", "That kind of notification can't be turned off.");
  await setNotifyPref(user.id, kind, on, channel);
  return Response.json(await accountJson(request, user.id));
});

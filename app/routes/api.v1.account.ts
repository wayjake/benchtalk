import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiUser } from "~/utils/api.server";
import { accountJson, saveName } from "~/utils/account-api.server";

// GET   /api/v1/account -> { name, email, notifications, calendar }
//       The person's own settings, the same as the web's Settings page:
//       each kind of notification with whether it comes as a push and (for
//       some staff kinds) by email, and their private calendar feed links.
// PATCH /api/v1/account { name } -> the same. An empty name is a 400.
export const loader = apiRoute("account", async ({ request, client }) => {
  const user = await requireApiUser(request, client);
  return Response.json(await accountJson(request, user.id));
});

const Body = z.object({ name: z.string().max(100) });

export const action = apiRoute("account.update", async ({ request, client }) => {
  if (request.method !== "PATCH") return apiError(405, "method_not_allowed", "Use PATCH.");
  const user = await requireApiUser(request, client);
  const { name } = await readBody(request, Body);
  const error = await saveName(user.id, name);
  if (error) return apiError(400, "bad_request", error);
  return Response.json(await accountJson(request, user.id));
});

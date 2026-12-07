import { apiRoute, postOnly, requireApiUser, revokeSession } from "~/utils/api.server";

// POST /api/v1/auth/logout -> 204. Revokes this device's token only.
export const loader = postOnly("auth.logout");

export const action = apiRoute("auth.logout", async ({ request, client }) => {
  const { sessionId } = await requireApiUser(request, client);
  await revokeSession(sessionId);
  return new Response(null, { status: 204 });
});

import { z } from "zod";
import { deleteAccount, ownedTeamPlan } from "~/utils/account-delete.server";
import { apiError, apiRoute, readBody, requireApiUser } from "~/utils/api.server";

// Account deletion, which App Store guideline 5.1.1(v) and Google Play require
// inside the app. What it removes and keeps: utils/account-delete.server.ts.
//
// GET  /api/v1/account/delete -> { teams: [{ name, nextOwner, archived }] }
//      for the confirm screen: each team they own goes to nextOwner, or is
//      archived when nextOwner is null.
// POST /api/v1/account/delete { confirm: true } -> 204. Every device is signed
//      out, this token included; the app goes back to Sign in.

export const loader = apiRoute("account.delete.plan", async ({ request, client }) => {
  const user = await requireApiUser(request, client);
  const plan = await ownedTeamPlan(user.id);
  return Response.json({ teams: plan.map(({ teamId: _, ...t }) => t) });
});

const Body = z.object({ confirm: z.literal(true) });

export const action = apiRoute("account.delete", async ({ request, client }) => {
  const user = await requireApiUser(request, client);
  await readBody(request, Body);
  if (!(await deleteAccount(user.id))) return apiError(404, "not_found", "That account is already deleted.");
  return new Response(null, { status: 204 });
});

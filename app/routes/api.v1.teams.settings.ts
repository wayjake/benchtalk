import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { jsonForm } from "~/utils/finances-staff.server";
import { SETTINGS_ACTIONS, SettingsError, teamSettings, teamSettingsAction } from "~/utils/team-settings.server";
import { inviteMadeJson, teamSettingsJson } from "~/utils/team-settings-json";
import { getTeamForUser } from "~/utils/team-access.server";
import { teamWords } from "~/utils/team-words";
import { teamPath } from "~/utils/team-path";
import { APP_TIME_ZONE } from "~/utils/dates";

// A team's Settings (settings.team, settings.staff), team.settings.tsx.
//
// GET  /api/v1/teams/:teamId/settings -> 200 { isOwner, details, arrival, kind, staff, invites, invite, archive, webPath }
// POST the same { action, ... } -> 200 { page, message }, and for invite also { invite: { email, url, emailed, message } }
//
// Actions, with the web form's field names. Any staff member:
// - updateTeam { name, ageGroup, season, region, teamNumber }: region and teamNumber are left alone on adult teams
// - arriveDefaults { gameArriveMinutes, practiceArriveMinutes }: minutes, or null/0 for no arrival time
// Only the owner (403 for anyone else):
// - setKind { kind: "youth" | "adult" }: only while the team has no players
// - invite { email, role }, revokeInvite { inviteId }
// - setRole { userId, role }, removeMember { userId }
// - archive, unarchive
// A refusal is 400 with a message.
const Body = z.object({ action: z.enum(SETTINGS_ACTIONS) }).passthrough();

async function page(request: Request, userId: string, teamId: string) {
  // Read again after a change, so the name, kind and archive state are the saved ones
  const access = (await getTeamForUser(teamId, userId))!;
  const s = await teamSettings(access, request);
  return teamSettingsJson(s, userId, teamWords(access.team.kind), APP_TIME_ZONE, teamPath(access.team, "settings"));
}

export const loader = apiRoute("teams.settings", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  return Response.json(await page(request, user.id, team.id));
});

export const action = apiRoute("teams.settings.action", async ({ request, params, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  const access = await requireApiStaff(user.id, params.teamId);
  const body = await readBody(request, Body);
  const form = jsonForm(body);
  let done;
  try {
    done = await teamSettingsAction(access, user, body.action, form, request);
  } catch (e) {
    if (e instanceof SettingsError) return apiError(e.status, e.status === 403 ? "forbidden" : "bad_request", e.message);
    throw e;
  }
  const json = await page(request, user.id, access.team.id);
  if ("invite" in done) {
    const invite = inviteMadeJson(done.invite, json.invite?.emailConfigured ?? false);
    return Response.json({ page: json, message: invite.message, invite });
  }
  return Response.json({ page: json, message: done.success });
});

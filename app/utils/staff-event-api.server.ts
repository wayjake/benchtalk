import { z } from "zod";
import { apiError, requireApiStaff, requireApiUser, type ApiContext } from "~/utils/api.server";
import { getTeamEvent } from "~/utils/schedule.server";
import { loadStaffEvent, staffEventAction } from "~/utils/staff-event.server";
import { staffEventJson } from "~/utils/team-schedule";
import { parseId } from "~/utils/ids";
import type { ScheduleEvent } from "~/utils/schedule";

// What every /api/v1/teams/:teamId/events/:eventType/:eventId route shares:
// the staff gate, the event (404 unless it's this team's), and answering with
// the event page as it is now, so the app redraws from one response.

export async function requireStaffEvent({ request, params, client }: ApiContext) {
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  const event = await getTeamEvent(team.id, params.eventType ?? "", parseId(params.eventId));
  if (!event) throw apiError(404, "not_found", "That game or practice isn't on this team's schedule.");
  return { user, team, event };
}

export async function staffEventBody(team: { id: string; code: string }, event: ScheduleEvent) {
  return staffEventJson(await loadStaffEvent(team.id, event), team.code);
}

/** A job as the app sends it, the same fields as the web's job form */
export const JobBody = z.object({
  title: z.string(),
  details: z.string().nullish(),
  timing: z.enum(["before", "during", "after"]).nullish(),
  mode: z.enum(["volunteer", "assigned"]).nullish(),
  spots: z.number().int().nullish(),
});

const CODES = { 400: "bad_request", 404: "not_found", 409: "conflict" } as const;

type Fields = Record<string, unknown>;

/**
 * Runs one of the web event page's actions (staffEventAction) with the app's
 * JSON fields, then answers with the event page, plus `message` when the
 * action has one to show (reminders). `fields` can read the body: it runs
 * after the sign-in and staff checks, so a bad body never answers before them.
 */
export async function runStaffEventAction(ctx: ApiContext, intent: string, fields: Fields | (() => Promise<Fields>), status = 200) {
  const { user, team, event } = await requireStaffEvent(ctx);
  if (typeof fields === "function") fields = await fields();
  const values = fields;
  const form = { get: (name: string) => (values[name] === undefined || values[name] === null ? null : String(values[name])) };
  const result = await staffEventAction(intent, form, user.id, team.id, event);
  if ("error" in result) return apiError(result.status, CODES[result.status as keyof typeof CODES] ?? "bad_request", result.error);
  const body = await staffEventBody(team, event);
  return Response.json("message" in result ? { message: result.message, ...body } : body, { status });
}

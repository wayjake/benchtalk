import { apiError, apiRoute } from "~/utils/api.server";
import { readStatusBody, requirePractice } from "~/utils/schedule-edit-api.server";
import { editPracticeForm, findPractice, setPracticeStatus } from "~/utils/schedule-edit.server";

// POST /api/v1/teams/:teamId/practices/:practiceId/status { status: "cancelled" | "scheduled",
// notify, title?, body? } -> 200 the practice form
// Cancels a practice (it stays on the schedule, crossed out) or puts it back
// on, as the web's sheet. With notify, families get the title and message as a
// push and the message in the team chat with the event card; the form's
// `statusChange` has the words to start from. 400 when notify is on without both.
export const loader = apiRoute("teams.practice.status", async () => apiError(405, "method_not_allowed", "Use POST."));

export const action = apiRoute("teams.practice.status.change", async (ctx) => {
  if (ctx.request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const { user, team, practice } = await requirePractice(ctx);
  const { to, form } = await readStatusBody(ctx.request);
  const result = await setPracticeStatus(team, user, practice, to, form);
  if ("error" in result) return apiError(400, "bad_request", result.error);
  return Response.json(await editPracticeForm(team, (await findPractice(team.id, practice.id))!));
});

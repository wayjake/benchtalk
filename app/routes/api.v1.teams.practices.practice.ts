import { apiError, apiRoute } from "~/utils/api.server";
import { readPracticeBody, requirePractice } from "~/utils/schedule-edit-api.server";
import { editPracticeForm, findPractice, removePractices, updatePractice } from "~/utils/schedule-edit.server";

// GET    /api/v1/teams/:teamId/practices/:practiceId -> 200 the practice form with its values
// PATCH  /api/v1/teams/:teamId/practices/:practiceId { date, startTime?, endTime?, location?,
//        notes?, arriveMinutes?, applyToSeries?, notifyFamilies? } -> 200 the practice form
// DELETE /api/v1/teams/:teamId/practices/:practiceId?andLater=1 -> 200 { deleted }
// As the web's Edit practice. The date moves only this one; applyToSeries
// gives the later ones in its series the same time, arrival, place and notes.
// Deleting is quiet and takes RSVPs and jobs along; andLater deletes the later
// ones in its series too. 404 when the practice isn't this team's.
export const loader = apiRoute("teams.practice", async (ctx) => {
  const { team, practice } = await requirePractice(ctx);
  return Response.json(await editPracticeForm(team, practice));
});

export const action = apiRoute("teams.practice.change", async (ctx) => {
  const { request } = ctx;
  if (request.method === "DELETE") {
    const { team, practice } = await requirePractice(ctx);
    const deleted = await removePractices(team, practice, new URL(request.url).searchParams.get("andLater") === "1");
    return Response.json({ deleted });
  }
  if (request.method !== "PATCH") return apiError(405, "method_not_allowed", "Use PATCH or DELETE.");
  const { user, team, practice } = await requirePractice(ctx);
  const result = await updatePractice(team, user, practice, await readPracticeBody(request));
  if ("error" in result) return apiError(400, "bad_request", result.error);
  return Response.json(await editPracticeForm(team, (await findPractice(team.id, practice.id))!));
});

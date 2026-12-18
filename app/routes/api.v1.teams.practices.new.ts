import { apiRoute } from "~/utils/api.server";
import { requireScheduleStaff } from "~/utils/schedule-edit-api.server";
import { newPracticeForm } from "~/utils/schedule-edit.server";

// GET /api/v1/teams/:teamId/practices/new -> 200 the practice form
// (practiceFormJson in schedule-forms.ts): what a new one starts as (weekly,
// Tuesdays and Thursdays, 5:30 to 7:00 PM, eight weeks) and the Arrive
// choices. Staff only.
export const loader = apiRoute("teams.practices.new", async (ctx) => {
  const { team } = await requireScheduleStaff(ctx);
  return Response.json(newPracticeForm(team));
});

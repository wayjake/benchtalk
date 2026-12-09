import { apiRoute, requireApiUser } from "~/utils/api.server";
import { getKids } from "~/utils/family.server";
import { loadFamilySchedule } from "~/utils/family-schedule.server";
import { familyScheduleJson } from "~/utils/family-schedule";

// GET /api/v1/family/schedule: every game, practice and tournament from today
// on, on every team the person has kids on, with each kid's RSVP, the jobs and
// what changed. The rules are the web family schedule's (family-schedule.server.ts);
// the shape is family-schedule.ts. Someone with no kids gets empty lists.
export const loader = apiRoute("family.schedule", async ({ request, client }) => {
  const user = await requireApiUser(request, client);
  const kids = await getKids(user.id);
  const s = await loadFamilySchedule(user.id, kids);
  return Response.json(
    familyScheduleJson({
      ...s,
      userId: user.id,
      kids: kids.map((k) => ({
        playerId: k.playerId,
        name: k.name,
        teamId: k.teamId,
        teamCode: k.teamCode,
        teamName: k.teamName,
        teamKind: k.teamKind,
        guestUntil: k.guestUntil,
      })),
    })
  );
});

import { apiError, apiRoute } from "~/utils/api.server";
import { getAnnouncementTracker } from "~/utils/announcements.server";
import { trackerJson } from "~/utils/announcement-json";
import { requireAnnouncer } from "~/utils/announcement-api.server";
import { parseId } from "~/utils/ids";
import { teamPath } from "~/utils/team-path";

// GET /api/v1/teams/:teamId/announcements/:announcementId -> 200 tracker
// The tracker, as the web's: how many did what was asked, the filters with
// their counts, and each family's row (its badge, the timeline of the email,
// their latest reply). Any staff member reads it; `remind` and `retry` are
// there only for the sender, and so is each private thread (`conversationId`).
export const loader = apiRoute("teams.announcements.detail", async ({ request, params, client }) => {
  const { user, team, words } = await requireAnnouncer(request, client, params.teamId);
  const tracker = await getAnnouncementTracker(parseId(params.announcementId), team.id, user.id);
  if (!tracker) return apiError(404, "not_found", "That announcement isn't there.");
  return Response.json({
    ...trackerJson({ ...tracker, viewerId: user.id, words }),
    webPath: teamPath(team.code, `announcements/${tracker.announcement.id}`),
  });
});

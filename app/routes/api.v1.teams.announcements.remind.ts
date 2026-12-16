import { apiRoute, postOnly } from "~/utils/api.server";
import { remindAnnouncement } from "~/utils/announcements.server";
import { requireAnnouncer, requireEmail, requireOwnAnnouncement } from "~/utils/announcement-api.server";

// POST /api/v1/teams/:teamId/announcements/:announcementId/remind -> 200 { reminded }
// Emails a reminder to each family who hasn't done what was asked, as the
// web's Remind. Only the sender (403 otherwise): replies land in their
// private threads. 503 when email isn't set up.
export const loader = postOnly("teams.announcements.remind");

export const action = apiRoute("teams.announcements.remind", async ({ request, params, client }) => {
  const { user, team } = await requireAnnouncer(request, client, params.teamId);
  const id = await requireOwnAnnouncement(team.id, user.id, params.announcementId);
  requireEmail();
  return Response.json(await remindAnnouncement(request, id, team.id, user));
});

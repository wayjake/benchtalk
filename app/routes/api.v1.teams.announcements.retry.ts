import { apiRoute, postOnly } from "~/utils/api.server";
import { retryFailedAnnouncement } from "~/utils/announcements.server";
import { requireAnnouncer, requireEmail, requireOwnAnnouncement } from "~/utils/announcement-api.server";

// POST /api/v1/teams/:teamId/announcements/:announcementId/retry -> 200 { resent, stillFailed }
// Sends again to the families whose email didn't go out, as the web's "Send
// again". A second call while one is running sends each family once (rows are
// claimed first). Only the sender (403 otherwise). 503 when email isn't set up.
export const loader = postOnly("teams.announcements.retry");

export const action = apiRoute("teams.announcements.retry", async ({ request, params, client }) => {
  const { user, team } = await requireAnnouncer(request, client, params.teamId);
  const id = await requireOwnAnnouncement(team.id, user.id, params.announcementId);
  requireEmail();
  const { resent, failed } = await retryFailedAnnouncement(request, id, team.id, user);
  return Response.json({ resent, stillFailed: failed });
});

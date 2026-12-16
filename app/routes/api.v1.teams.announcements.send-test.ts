import { apiError, apiRoute, postOnly, readBody } from "~/utils/api.server";
import { sendTestAnnouncement } from "~/utils/announcements.server";
import { Draft, requireAnnouncer, requireEmail } from "~/utils/announcement-api.server";
import { OBJECTIONABLE_MESSAGE, isObjectionable } from "~/utils/moderation";

// POST /api/v1/teams/:teamId/announcements/test { subject, body, ask, familyEmails } -> 200 { sentTo }
// (familyEmails may be empty here: it only changes what the preview says about replies)
// "Send a test to me": the email families would get, to the sender's own
// inbox. Nothing is recorded and nothing goes in the app. 503 when email
// isn't set up, 502 when the email didn't go (`message` says why).
export const loader = postOnly("teams.announcements.test");

export const action = apiRoute("teams.announcements.test", async ({ request, params, client }) => {
  const { user, team } = await requireAnnouncer(request, client, params.teamId);
  const b = await readBody(request, Draft);
  if (isObjectionable(`${b.subject}\n${b.body}`)) return apiError(400, "bad_request", OBJECTIONABLE_MESSAGE);
  requireEmail();
  const result = await sendTestAnnouncement({ request, teamId: team.id, coach: user, subject: b.subject, body: b.body, ask: b.ask, familyEmails: b.familyEmails });
  if (!result.sent) return apiError(502, "server_error", result.error ?? "The test didn't send.");
  return Response.json({ sentTo: user.email });
});

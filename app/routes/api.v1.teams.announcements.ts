import { apiError, apiRoute, readBody } from "~/utils/api.server";
import { listAnnouncements, sendAnnouncement } from "~/utils/announcements.server";
import { announcementRowJson } from "~/utils/announcement-json";
import { Send, requireAnnouncer, requireEmail } from "~/utils/announcement-api.server";
import { OBJECTIONABLE_MESSAGE, isObjectionable } from "~/utils/moderation";
import { teamPath } from "~/utils/team-path";

// GET /api/v1/teams/:teamId/announcements -> 200 { announcements, webPath }
// The team's announcements, newest first, as the web's list: what each asked
// for and how many did it. Staff only (404 otherwise), any staff member.
export const loader = apiRoute("teams.announcements", async ({ request, params, client }) => {
  const { team } = await requireAnnouncer(request, client, params.teamId);
  const rows = await listAnnouncements(team.id);
  return Response.json({ announcements: rows.map(announcementRowJson), webPath: teamPath(team.code, "announcements") });
});


// POST /api/v1/teams/:teamId/announcements { subject, body, ask, familyEmails } -> 201 { id }
// Emails each family and puts the copy in the app, as the web's Send: in the
// team chat when it goes to every family, otherwise in each family's private
// thread with the sender. It takes a few seconds (one email per family).
// Never retried by the app on its own: a second call is a second
// announcement. 503 when email isn't set up, 400 for a word the app doesn't
// allow or no family on the team among those emails.
export const action = apiRoute("teams.announcements.send", async ({ request, params, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const { user, team, words } = await requireAnnouncer(request, client, params.teamId);
  const b = await readBody(request, Send);
  if (isObjectionable(`${b.subject}\n${b.body}`)) return apiError(400, "bad_request", OBJECTIONABLE_MESSAGE);
  requireEmail();
  const announcement = await sendAnnouncement({ request, teamId: team.id, coach: user, subject: b.subject, body: b.body, ask: b.ask, familyEmails: b.familyEmails });
  if (!announcement) return apiError(400, "bad_request", `None of those ${words.families} are on this team.`);
  return Response.json({ id: announcement.id }, { status: 201 });
});

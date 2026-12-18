import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { listCoachConversations } from "~/utils/messages.server";
import { archivedChannels } from "~/utils/channels.server";
import { countUnmatched } from "~/utils/inbound-email.server";
import { countOpenReports } from "~/utils/moderation.server";
import { conversationRowJson } from "~/utils/conversation-json";
import { startConversation } from "~/utils/groups.server";
import { teamPath } from "~/utils/team-path";
import { eq } from "drizzle-orm";
import { db, users } from "~/db";

// GET /api/v1/teams/:teamId/conversations -> 200 { conversations, emailsToSort, openReports, webPaths }
// A staff member's Messages list, as the web's (listCoachConversations): the
// team chat and the channels they can read, then their own private threads
// with families (`emailOnly` for a family not on the app yet) and their
// groups, by latest message. No other staff member's private threads: those
// are only theirs. `emailsToSort` counts emails that came in for no clear
// family (GET /teams/:teamId/emails-to-sort), and `openReports` the reports
// staff haven't handled (GET /teams/:teamId/reports). `archivedChannels` are
// the read-only channels this person can see, listed apart (open one to
// unarchive it). 404 for anyone not on the
// team's staff.
export const loader = apiRoute("teams.conversations", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  // Admins also count emails that matched no team
  const [{ role }] = await db.select({ role: users.role }).from(users).where(eq(users.id, user.id)).limit(1);
  const [list, emailsToSort, archived, openReports] = await Promise.all([
    listCoachConversations(team.id, user.id),
    countUnmatched({ id: user.id, role }, team.id),
    archivedChannels(team.id, user.id),
    countOpenReports(team.id),
  ]);
  return Response.json({
    conversations: list.map(conversationRowJson),
    emailsToSort,
    openReports,
    archivedChannels: archived.map((c) => ({ id: c.id, name: c.name })),
    webPaths: { messages: teamPath(team.code, "messages"), newChannel: teamPath(team.code, "messages/channels/new") },
  });
});

// POST /api/v1/teams/:teamId/conversations { keys, name? } -> 201 { id }
// From the New message picker (GET /teams/:teamId/people), as the web's: one
// family and no name opens this staff member's private thread with them;
// anyone else, or any pick with a name, is a group chat only its members can
// read. A refusal is 400 with a message to show.
const Body = z.object({ keys: z.array(z.string().max(80)).min(1).max(100), name: z.string().max(200).optional() });

export const action = apiRoute("teams.conversations.start", async ({ request, params, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  const b = await readBody(request, Body);
  const started = await startConversation(team.id, { id: user.id, side: "coach" }, b.keys, b.name ?? "");
  if ("error" in started) return apiError(400, "bad_request", started.error);
  return Response.json({ id: started.conversationId }, { status: 201 });
});

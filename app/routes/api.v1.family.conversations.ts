import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiUser } from "~/utils/api.server";
import { getKids } from "~/utils/family.server";
import { listParentConversations } from "~/utils/messages.server";
import { conversationRowJson } from "~/utils/conversation-json";
import { openStaffThread } from "~/utils/conversation-api.server";
import { startConversation } from "~/utils/groups.server";

// GET /api/v1/family/conversations -> 200 { conversations }
// The family's Messages list, as on the web (listParentConversations): per
// team the team chat and its channels, then private threads and groups by
// latest message, then staff they haven't written to yet (id null, `start`
// says how to open one).
export const loader = apiRoute("family.conversations", async ({ request, client }) => {
  const user = await requireApiUser(request, client);
  const kids = await getKids(user.id);
  const teams = [...new Map(kids.map((k) => [k.teamId, { teamId: k.teamId, teamCode: k.teamCode, teamName: k.teamName }])).values()];
  const list = await listParentConversations(user.id, teams);
  return Response.json({ conversations: list.map(conversationRowJson) });
});

// POST /api/v1/family/conversations { teamId, staffId } -> 201 { id }
// Opens the private thread with one staff member, making it the first time
// (the web's /family/messages/with). 404 for someone not on that team's
// staff; 403 forbidden across a block.
//
// POST /api/v1/family/conversations { teamId, keys, name? } -> 201 { id }
// From the New message picker (GET /family/people): one staff member and no
// name opens the private thread with them; anyone else, or any pick with a
// name, is a group chat only its members can read. The same people again,
// unnamed, open the same group. A refusal is 400 with a message to show.
const Body = z.union([
  z.object({ teamId: z.string().uuid(), staffId: z.string().uuid() }),
  z.object({ teamId: z.string().uuid(), keys: z.array(z.string().max(80)).min(1).max(100), name: z.string().max(200).optional() }),
]);

export const action = apiRoute("family.conversations.open", async ({ request, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  const b = await readBody(request, Body);
  const teamIds = [...new Set((await getKids(user.id)).map((k) => k.teamId))];
  if ("keys" in b) {
    if (!teamIds.includes(b.teamId)) return apiError(404, "not_found", "You're not on that team.");
    const started = await startConversation(b.teamId, { id: user.id, side: "parent" }, b.keys, b.name ?? "");
    if ("error" in started) return apiError(400, "bad_request", started.error);
    return Response.json({ id: started.conversationId }, { status: 201 });
  }
  const opened = await openStaffThread(user.id, teamIds, b.teamId, b.staffId);
  if ("error" in opened) {
    return opened.error === "blocked"
      ? apiError(403, "forbidden", "You can't start a conversation with them.")
      : apiError(404, "not_found", "They're not on the team staff.");
  }
  return Response.json({ id: opened.conversation.id }, { status: 201 });
});

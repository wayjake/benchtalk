import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiUser } from "~/utils/api.server";
import { requireConversation } from "~/utils/conversation-api.server";
import { groupView, handleGroupAction } from "~/utils/groups.server";
import { channelView, handleChannelAction } from "~/utils/channels.server";
import { channelAboutJson, groupAboutJson } from "~/utils/conversation-json";
import { eq } from "drizzle-orm";
import { db, conversations } from "~/db";

// Who's in a group chat or channel, as the family thread's people panel shows
// it (GroupPanel, ChannelPanel). Loaded when the panel opens, not with every
// page of messages: listing who could be added reads the whole team.
//
// GET  /api/v1/conversations/:id/people -> 200 the group or channel
// POST /api/v1/conversations/:id/people
//      group:   { action: "rename", name } | { action: "add", keys } | { action: "remove", memberId } | { action: "leave" }
//      channel: { action: "leave" } (managing a channel is on the web for now)
//      -> 200 the group or channel again, or { left: true }. Only a group's
//         organizer renames, adds and removes (403 otherwise); a refusal is 400.
// Other conversations are 404: a private thread or the team chat has no panel.

type Conversation = typeof conversations.$inferSelect;
type Viewer = { id: string; name: string | null; email: string };
type Side = "coach" | "parent";

async function about(conversation: Conversation, viewer: Viewer, side: Side) {
  if (conversation.kind === "group") return groupAboutJson(await groupView(conversation, viewer.id), viewer.id);
  // As the web thread on this person's side sees a channel
  return channelAboutJson(await channelView(conversation, { id: viewer.id, side }), viewer.id);
}

async function panelConversation(request: Request, client: Parameters<typeof requireApiUser>[1], id: string | undefined) {
  const user = await requireApiUser(request, client);
  const found = await requireConversation(user.id, id);
  const kind = found.conversation.kind;
  if (kind !== "group" && kind !== "channel") throw apiError(404, "not_found", "Only group chats and channels have people to show.");
  return { user, conversation: found.conversation, side: found.viewer };
}

export const loader = apiRoute("conversations.people", async ({ request, params, client }) => {
  const { user, conversation, side } = await panelConversation(request, client, params.conversationId);
  return Response.json(await about(conversation, user, side));
});

const Body = z.discriminatedUnion("action", [
  z.object({ action: z.literal("rename"), name: z.string().max(200) }),
  z.object({ action: z.literal("add"), keys: z.array(z.string().max(80)).min(1).max(100) }),
  z.object({ action: z.literal("remove"), memberId: z.string().uuid() }),
  z.object({ action: z.literal("leave") }),
]);

export const action = apiRoute("conversations.people.change", async ({ request, params, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const { user, conversation, side } = await panelConversation(request, client, params.conversationId);
  const b = await readBody(request, Body);

  if (conversation.kind === "channel") {
    if (b.action !== "leave") {
      return side === "coach"
        ? apiError(400, "bad_request", "Change a channel on the web for now.")
        : apiError(403, "forbidden", "Only staff can change a channel.");
    }
    // Only someone picked into it can leave; everyone else reads it by its audience
    const view = await channelView(conversation, { id: user.id, side });
    if (!view.canLeave) return apiError(400, "bad_request", "You're in this channel as part of the team, so you can't leave it.");
    const form = new FormData();
    form.set("_action", "channelLeave");
    await handleChannelAction(form, conversation, { id: user.id, side });
    return Response.json({ left: true });
  }

  // A group: the web's own form intents, built from the checked body
  const form = new FormData();
  if (b.action === "rename") {
    form.set("_action", "groupRename");
    form.set("name", b.name);
  } else if (b.action === "add") {
    form.set("_action", "groupAdd");
    for (const key of b.keys) form.append("key", key);
  } else if (b.action === "remove") {
    form.set("_action", "groupRemove");
    form.set("memberId", b.memberId);
  } else {
    form.set("_action", "groupLeave");
  }
  const result = await handleGroupAction(form, conversation, user);
  if (!result) return apiError(400, "bad_request", "That change isn't possible here.");
  if ("left" in result) return Response.json({ left: true });
  if ("error" in result) {
    const organizerOnly = result.error.startsWith("Only the group's organizer");
    return apiError(organizerOnly ? 403 : 400, organizerOnly ? "forbidden" : "bad_request", result.error);
  }
  // Read again: a rename changed the row
  const [fresh] = await db.select().from(conversations).where(eq(conversations.id, conversation.id)).limit(1);
  return Response.json(await about(fresh ?? conversation, user, side));
});

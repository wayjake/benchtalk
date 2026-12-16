import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiUser } from "~/utils/api.server";
import { requireConversation } from "~/utils/conversation-api.server";
import { groupView, handleGroupAction } from "~/utils/groups.server";
import { channelView, handleChannelAction } from "~/utils/channels.server";
import { channelAboutJson, channelAudiencesJson, groupAboutJson } from "~/utils/conversation-json";
import { audienceOptions } from "~/utils/channels";
import { eq } from "drizzle-orm";
import { db, conversations } from "~/db";

// Who's in a group chat or channel, as the family thread's people panel shows
// it (GroupPanel, ChannelPanel). Loaded when the panel opens, not with every
// page of messages: listing who could be added reads the whole team.
//
// GET  /api/v1/conversations/:id/people -> 200 the group or channel
// POST /api/v1/conversations/:id/people
//      group:   { action: "rename", name } | { action: "add", keys } | { action: "remove", memberId } | { action: "leave" }
//      channel: { action: "leave" }, and for staff (403 for a family):
//               { action: "save", name, topic, audience, staffOnlyPosts } | { action: "add", keys }
//               | { action: "remove", memberId } | { action: "archive" } | { action: "unarchive" }
//      -> 200 the group or channel again, or { left: true }. Only a group's
//         organizer renames, adds and removes (403 otherwise); a refusal is 400.
// Staff see a channel's `audience` and who could be added (`addable`); an
// archived channel only unarchives.
// Other conversations are 404: a private thread or the team chat has no panel.

type Conversation = typeof conversations.$inferSelect;
type Viewer = { id: string; name: string | null; email: string };
type Side = "coach" | "parent";

async function about(conversation: Conversation, viewer: Viewer, side: Side) {
  if (conversation.kind === "group") return groupAboutJson(await groupView(conversation, viewer.id), viewer.id);
  // As the web thread on this person's side sees a channel; staff also get the kinds of channel, to change it
  const view = await channelView(conversation, { id: viewer.id, side });
  const json = channelAboutJson(view, viewer.id);
  return view.canManage ? { ...json, audiences: channelAudiencesJson(audienceOptions(view.teamKind)) } : json;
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
  z.object({
    action: z.literal("save"),
    name: z.string().max(200),
    topic: z.string().max(500).optional(),
    audience: z.enum(["everyone", "staff", "families", "private"]),
    staffOnlyPosts: z.boolean(),
  }),
  z.object({ action: z.literal("archive") }),
  z.object({ action: z.literal("unarchive") }),
]);

export const action = apiRoute("conversations.people.change", async ({ request, params, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const { user, conversation, side } = await panelConversation(request, client, params.conversationId);
  const b = await readBody(request, Body);

  if (conversation.kind === "channel") {
    if (b.action !== "leave") {
      if (side !== "coach") return apiError(403, "forbidden", "Only staff can change a channel.");
      if (b.action === "rename") return apiError(400, "bad_request", "Use save to rename a channel.");
      // The web's own form intents, built from the checked body
      const form = new FormData();
      if (b.action === "save") {
        form.set("_action", "channelSave");
        form.set("name", b.name);
        form.set("topic", b.topic ?? "");
        form.set("audience", b.audience);
        if (b.staffOnlyPosts) form.set("staffOnlyPosts", "1");
      } else if (b.action === "add") {
        form.set("_action", "channelAdd");
        for (const key of b.keys) form.append("key", key);
      } else if (b.action === "remove") {
        form.set("_action", "channelRemove");
        form.set("memberId", b.memberId);
      } else {
        form.set("_action", b.action === "archive" ? "channelArchive" : "channelUnarchive");
      }
      const result = await handleChannelAction(form, conversation, { id: user.id, side });
      if (!result || "error" in result) return apiError(400, "bad_request", result?.error ?? "That change isn't possible here.");
      const [fresh] = await db.select().from(conversations).where(eq(conversations.id, conversation.id)).limit(1);
      // Made private without you in it isn't possible (the maker stays in), so it's still yours to see
      return Response.json(await about(fresh ?? conversation, user, side));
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
  if (b.action === "save" || b.action === "archive" || b.action === "unarchive") return apiError(400, "bad_request", "Only a channel changes that way.");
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

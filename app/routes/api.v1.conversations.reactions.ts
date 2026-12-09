import { z } from "zod";
import { apiError, apiRoute, postOnly, readBody, requireApiUser } from "~/utils/api.server";
import { getMessageForViewer, toggleReaction } from "~/utils/messages.server";
import { messagesFor, requireConversation } from "~/utils/conversation-api.server";
import { sendRefusal } from "~/utils/conversation-json";
import { isReaction } from "~/utils/reactions";
import { parseId } from "~/utils/ids";

// POST /api/v1/conversations/:conversationId/messages/:messageId/reactions { emoji } -> 200 { message }
// Adds the reaction, or takes it back if this person already had it, and
// answers with the message as it is now. `emoji` is one of the conversation's
// `reactions`. The author gets a push for a new one.
const Body = z.object({ emoji: z.string().max(16) });

export const loader = postOnly("conversations.reactions");

export const action = apiRoute("conversations.react", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const found = await requireConversation(user.id, params.conversationId);
  const b = await readBody(request, Body);
  if (!found.canReply) {
    return apiError(403, "forbidden", sendRefusal({ kind: found.conversation.kind, canPost: found.canPost, canReply: false, replyTo: null, body: "" })!);
  }
  if (!isReaction(b.emoji)) return apiError(400, "bad_request", "Pick one of the reactions.");
  const messageId = parseId(params.messageId);
  if (!messageId || !(await toggleReaction(found.conversation, user, messageId, b.emoji))) {
    return apiError(404, "not_found", "That message isn't there anymore.");
  }
  const message = await getMessageForViewer(found.conversation.id, messageId, user.id);
  const [json] = message ? await messagesFor(found.conversation, user.id, [message]) : [null];
  return Response.json({ message: json });
});

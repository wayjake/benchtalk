import { apiError, apiRoute, postOnly, requireApiUser } from "~/utils/api.server";
import { getMessageForViewer } from "~/utils/messages.server";
import { acknowledgeFromThread } from "~/utils/announcements.server";
import { messagesFor, requireConversation } from "~/utils/conversation-api.server";
import { parseId } from "~/utils/ids";

// POST /api/v1/conversations/:conversationId/messages/:messageId/ack -> 200 { message }
// "Got it" on an announcement (a message whose `announcement.ask` is "ack"),
// in the team chat or the family's private thread. Counts for the family, so
// the other parent sees it answered too. Answering again is fine. 404 when
// the message isn't an announcement sent to this family.
export const loader = postOnly("conversations.ack");

export const action = apiRoute("conversations.ack", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const found = await requireConversation(user.id, params.conversationId);
  const messageId = parseId(params.messageId);
  if (!messageId || !(await acknowledgeFromThread(messageId, found.conversation, user.id))) {
    return apiError(404, "not_found", "That isn't an announcement sent to you.");
  }
  const message = await getMessageForViewer(found.conversation.id, messageId, user.id);
  const [json] = message ? await messagesFor(found.conversation, user.id, [message]) : [null];
  return Response.json({ message: json });
});

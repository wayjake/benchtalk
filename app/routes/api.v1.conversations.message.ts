import { apiError, apiRoute, requireApiUser } from "~/utils/api.server";
import { deleteMessage, getMessageForViewer } from "~/utils/messages.server";
import { messagesFor, requireConversation } from "~/utils/conversation-api.server";
import { parseId } from "~/utils/ids";

// DELETE /api/v1/conversations/:conversationId/messages/:messageId -> 200 { message }
// Deletes your own message in a private thread (`canDelete` on the message).
// Answers with what's left: a placeholder while replies hang under it, or
// null when it's gone. 404 when it can't be deleted.
export const loader = apiRoute("conversations.message", async () => apiError(405, "method_not_allowed", "Use DELETE."), { allowOutdated: true });

export const action = apiRoute("conversations.message.delete", async ({ request, params, client }) => {
  if (request.method !== "DELETE") return apiError(405, "method_not_allowed", "Use DELETE.");
  const user = await requireApiUser(request, client);
  const found = await requireConversation(user.id, params.conversationId);
  const messageId = parseId(params.messageId);
  if (!messageId || !(await deleteMessage(found.conversation, user.id, messageId))) {
    return apiError(404, "not_found", "That message can't be deleted.");
  }
  const left = await getMessageForViewer(found.conversation.id, messageId, user.id);
  const [message] = left ? await messagesFor(found.conversation, user.id, [left]) : [null];
  return Response.json({ message });
});

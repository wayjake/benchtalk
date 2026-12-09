import { apiError, apiRoute, requireApiUser } from "~/utils/api.server";
import { getReplies } from "~/utils/messages.server";
import { conversationHeader, messagesFor, requireConversation } from "~/utils/conversation-api.server";
import { parseId } from "~/utils/ids";

// GET /api/v1/conversations/:conversationId/messages/:messageId/replies
//   -> 200 { conversation, root, replies }
// One thread: the message it hangs under and every reply, oldest first. A
// reply's id finds its root too. Reply with POST /messages and `replyTo`.
export const loader = apiRoute("conversations.replies", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const found = await requireConversation(user.id, params.conversationId);
  const thread = await getReplies(found.conversation.id, parseId(params.messageId), user.id);
  if (!thread) return apiError(404, "not_found", "That message isn't there anymore.");
  const [root, ...replies] = await messagesFor(found.conversation, user.id, [thread.root, ...thread.replies]);
  return Response.json({ conversation: await conversationHeader(found, user.id), root, replies });
});

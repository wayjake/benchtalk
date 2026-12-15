import { apiError, apiRoute, postOnly, requireApiUser } from "~/utils/api.server";
import { getMessageForViewer, resendCoachEmail } from "~/utils/messages.server";
import { messagesFor, requireConversation } from "~/utils/conversation-api.server";
import { parseId } from "~/utils/ids";

// POST /api/v1/conversations/:conversationId/messages/:messageId/email -> 200 { message }
// Emails your message to the family again after its email didn't go out
// (`email.error` on the message), as the web thread's "Try again". Only the
// staff member's own top-level message in their private thread. The message
// comes back with `email` as it stands now: `sentTo`, or a new `error`.
// 404 for anything else, including one already emailed.
export const loader = postOnly("conversations.message.email");

export const action = apiRoute("conversations.message.email", async ({ request, params, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  const found = await requireConversation(user.id, params.conversationId);
  const messageId = parseId(params.messageId);
  if (found.viewer !== "coach" || !messageId) return apiError(404, "not_found", "That message can't be emailed again.");
  const sent = await resendCoachEmail(found.conversation, messageId, user);
  if (!sent) return apiError(404, "not_found", "That message can't be emailed again.");
  const message = await getMessageForViewer(found.conversation.id, messageId, user.id);
  if (!message) return apiError(404, "not_found", "That message can't be emailed again.");
  const [json] = await messagesFor(found.conversation, user.id, [message]);
  return Response.json({ message: json });
});

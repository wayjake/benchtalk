import { apiRoute, postOnly, requireApiUser } from "~/utils/api.server";
import { markUnread } from "~/utils/messages.server";
import { requireConversation } from "~/utils/conversation-api.server";

// POST /api/v1/conversations/:conversationId/unread -> 204
// Mark unread, as in the web thread's header: the conversation counts as
// unread for this person everywhere until they open it again (the next
// POST /read clears it). It never moves the read marker, so the others' read
// receipts stay. The app leaves the thread without posting /read after it.
export const loader = postOnly("conversations.unread");

export const action = apiRoute("conversations.unread", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const found = await requireConversation(user.id, params.conversationId);
  await markUnread(found.conversation.id, user.id);
  return new Response(null, { status: 204 });
});

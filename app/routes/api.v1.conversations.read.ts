import { apiRoute, postOnly, requireApiUser } from "~/utils/api.server";
import { markConversationRead } from "~/utils/read-receipts.server";
import { requireConversation } from "~/utils/conversation-api.server";

// POST /api/v1/conversations/:conversationId/read -> 204
// Everything in the conversation (replies too) counts as read, as when the
// web page opens. The app calls it while the thread is on screen, not on
// every load, so a background refresh never marks anything read.
export const loader = postOnly("conversations.read");

export const action = apiRoute("conversations.read", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const found = await requireConversation(user.id, params.conversationId);
  await markConversationRead(found.conversation, user.id);
  return new Response(null, { status: 204 });
});

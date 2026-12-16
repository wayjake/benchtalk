import { z } from "zod";
import { apiError, apiRoute, postOnly, readBody, requireApiUser } from "~/utils/api.server";
import { setNeedsReply } from "~/utils/messages.server";
import { requireConversation } from "~/utils/conversation-api.server";

// POST /api/v1/conversations/:conversationId/done { done } -> 204
// Mark done, as the tracker's family panel: done clears the family's "Reply
// waiting", false brings it back. Staff in a private thread with a family
// only (404 otherwise).
export const loader = postOnly("conversations.done");

const Body = z.object({ done: z.boolean() });

export const action = apiRoute("conversations.done", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const found = await requireConversation(user.id, params.conversationId);
  if (found.viewer !== "coach" || found.conversation.kind !== "direct") return apiError(404, "not_found", "That conversation isn't there.");
  const { done } = await readBody(request, Body);
  await setNeedsReply(found.conversation.id, !done);
  return new Response(null, { status: 204 });
});

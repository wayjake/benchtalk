import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiUser } from "~/utils/api.server";
import { getMessageForViewer, getThreadPageBefore, postMessage } from "~/utils/messages.server";
import { conversationHeader, messagesFor, requireConversation } from "~/utils/conversation-api.server";
import { receiptsJson, sendRefusal } from "~/utils/conversation-json";
import { getReadReceipts } from "~/utils/read-receipts.server";
import { OBJECTIONABLE_MESSAGE } from "~/utils/moderation";
import { parseId } from "~/utils/ids";

// GET /api/v1/conversations/:conversationId/messages?before=<messageId>&limit=30
//   -> 200 { conversation, messages, hasOlder, receipts }
// The newest top-level messages (replies live under them, see /replies),
// oldest first. `before` pages back from a message id. Reading doesn't mark
// anything read: the app posts /read when the person is actually looking.
// `receipts` is who has read how far, for the ticks and "Seen by".
export const loader = apiRoute("conversations.messages", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const found = await requireConversation(user.id, params.conversationId);
  const query = new URL(request.url).searchParams;
  const before = query.get("before");
  if (before != null && !parseId(before)) return apiError(400, "bad_request", "before must be a message id.");
  const limit = Math.min(Math.max(Number(query.get("limit")) || 30, 1), 100);
  const page = await getThreadPageBefore(found.conversation.id, user.id, limit, parseId(before));
  return Response.json({
    conversation: await conversationHeader(found, user.id),
    messages: await messagesFor(found.conversation, user.id, page.messages),
    hasOlder: page.hasOlder,
    receipts: receiptsJson(await getReadReceipts(found.conversation)),
  });
});

// POST /api/v1/conversations/:conversationId/messages { body, clientId?, replyTo?, email? } -> 201 { message }
// Sends a message, or a reply in the thread under `replyTo`. `clientId` (8 to
// 64 letters, digits and dashes, one per send) makes a retry post once.
// `email: true` also emails it to the family, as the web's "Send by email"
// tick: only staff in a private thread (`delivery` in the header), and never
// a reply. Anyone else's `email` is ignored. A failed email doesn't fail the
// send: the message's `email.error` says why, and /email sends it again.
// 403 forbidden when this person can't post here (`message` says why);
// 400 for words BenchTalk doesn't allow.
const Body = z.object({
  body: z.string().max(10_000),
  clientId: z.string().max(64).optional(),
  replyTo: z.string().uuid().optional(),
  email: z.boolean().optional(),
});

export const action = apiRoute("conversations.send", async ({ request, params, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  const found = await requireConversation(user.id, params.conversationId);
  const b = await readBody(request, Body);
  const replyTo = b.replyTo ?? null;
  const refused = sendRefusal({ kind: found.conversation.kind, canPost: found.canPost, canReply: found.canReply, replyTo, body: b.body });
  if (refused) return apiError(refused === OBJECTIONABLE_MESSAGE ? 400 : 403, refused === OBJECTIONABLE_MESSAGE ? "bad_request" : "forbidden", refused);
  const clientId = b.clientId && /^[A-Za-z0-9-]{8,64}$/.test(b.clientId) ? b.clientId : null;
  const email = b.email === true && found.viewer === "coach" && found.conversation.kind === "direct" && !replyTo;
  const sent = await postMessage(found.conversation, user, b.body, { replyTo, clientId, email });
  if (!sent) return apiError(400, "bad_request", "Write a message first.");
  const message = await getMessageForViewer(found.conversation.id, sent.id, user.id);
  if (!message) return apiError(500, "server_error", "Something went wrong. Try again.");
  const [json] = await messagesFor(found.conversation, user.id, [message]);
  return Response.json({ message: json }, { status: 201 });
});

import type { Route } from "./+types/api.feed-post";
import { data } from "react-router";
import { z } from "zod";
import { getUser } from "~/utils/auth.server";
import { runPostAction } from "~/utils/feed.server";
import { MAX_COMMENT } from "~/utils/feed";
import { isId, parseId } from "~/utils/ids";

// POST /api/feed/posts/:postId: like, comment, delete a comment, delete the
// post. Access is checked against the post's own team. Answers with the post's
// fresh counts so the page can update without reloading its list.

const body = z.discriminatedUnion("intent", [
  z.object({ intent: z.literal("like"), liked: z.boolean() }),
  z.object({ intent: z.literal("comment"), clientId: z.string().uuid(), body: z.string().trim().min(1).max(MAX_COMMENT) }),
  z.object({ intent: z.literal("deleteComment"), commentId: z.string().refine((v) => isId(v), "Not an id") }),
  z.object({ intent: z.literal("delete") }),
]);

export async function action({ request, params }: Route.ActionArgs) {
  const user = await getUser(request, false);
  if (!user) throw new Response("Sign in again", { status: 401 });
  const parsed = body.safeParse(await request.json().catch(() => null));
  const postId = parseId(params.postId);
  if (!parsed.success || !postId) throw new Response("Bad request", { status: 400 });
  const b = parsed.data;

  const result = await runPostAction(user, postId, b);
  if (!result.ok) throw new Response(result.message, { status: result.status });
  return data(result.stats);
}

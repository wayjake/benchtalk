import { getComments, getFeedPage, getLikers, getPost, parentFeedTeamIds } from "~/utils/feed.server";
import { feedPostJson, postDetailJson, type FeedJsonOptions } from "~/utils/feed-json";

// The feed for the native apps (/api/v1/feed*): read through feed.server.ts,
// shaped by feed-json.ts. Media site paths resolve against the request's origin.

async function options(request: Request, viewerId: string): Promise<FeedJsonOptions & { teamIds: string[] }> {
  const teamIds = await parentFeedTeamIds(viewerId);
  return { viewerId, origin: new URL(request.url).origin, multipleTeams: teamIds.length > 1, teamIds };
}

/** Every team the person has kids on, newest first */
export async function familyFeedJson(request: Request, viewerId: string, page: { before?: string; limit?: number }) {
  const opts = await options(request, viewerId);
  const { posts, hasMore } = await getFeedPage({ viewerId, teamIds: opts.teamIds, beforeId: page.before, limit: page.limit });
  return { posts: posts.map((p) => feedPostJson(p, opts)), hasMore };
}

/** One post with its comments and likes, or null when it's gone, blocked or on someone else's team */
export async function postDetail(request: Request, viewerId: string, postId: string) {
  const found = await getPost(postId, viewerId);
  if (!found) return null;
  const { post } = found;
  const [comments, likers, opts] = await Promise.all([getComments(post.id, post.teamId, viewerId), getLikers(post.id), options(request, viewerId)]);
  return postDetailJson(post, comments, likers, opts);
}

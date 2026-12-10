// The team feed as the native apps get it (/api/v1/feed, docs/api/v1/README.md
// "Feed"). Pure, so it's unit tested: the server reads posts with
// feed.server.ts and this decides what leaves. Media addresses are made
// absolute (UploadThing's already are; the demo's are site paths), and the
// labels are the web's own.

type Role = "coach" | "assistant-coach" | "team-manager";
type Author = { id: string; name: string; role: Role | null };
type Stats = { likes: number; liked: boolean; comments: number };

export type FeedPostIn = {
  id: string;
  teamId: string;
  teamName: string;
  caption: string | null;
  createdAt: string;
  author: Author;
  media: { id: string; type: "image" | "video"; url: string; displayUrl: string | null; width: number | null; height: number | null }[];
  stats: Stats;
  canDelete: boolean;
};

export type CommentIn = { id: string; clientId: string; body: string; createdAt: string; author: Author; canDelete: boolean };

/** "Jordan and Maria", "Jordan, Maria and 3 others": first names, newest likes first */
export function likedByLabel(likers: { name: string }[]) {
  const names = likers.map((l) => l.name.split(" ")[0]);
  if (names.length <= 2) return names.join(" and ");
  const others = names.length - 2;
  return `${names.slice(0, 2).join(", ")} and ${others} ${others === 1 ? "other" : "others"}`;
}

/** An address the app can load: absolute ones as they are, site paths against the server's origin */
export function absoluteUrl(url: string, origin: string) {
  if (/^https?:\/\//i.test(url)) return url;
  if (url.startsWith("/") && !url.startsWith("//")) return `${origin.replace(/\/+$/, "")}${url}`;
  return null;
}

export type FeedJsonOptions = { viewerId: string; origin: string; multipleTeams: boolean };

export function feedPostJson(post: FeedPostIn, { viewerId, origin, multipleTeams }: FeedJsonOptions) {
  const mine = post.author.id === viewerId;
  return {
    id: post.id,
    teamId: post.teamId,
    // Only when the person sees more than one team's posts, as on the web
    teamName: multipleTeams ? post.teamName : null,
    caption: post.caption,
    createdAt: post.createdAt,
    author: { id: post.author.id, name: post.author.name, role: post.author.role },
    mine,
    media: post.media.flatMap((m) => {
      const url = absoluteUrl(m.url, origin);
      if (!url) return [];
      const display = m.displayUrl ? absoluteUrl(m.displayUrl, origin) : null;
      return [{ id: m.id, type: m.type, url, displayUrl: display, width: m.width, height: m.height }];
    }),
    stats: { likes: post.stats.likes, liked: post.stats.liked, comments: post.stats.comments },
    canDelete: post.canDelete,
    canReport: !mine,
  };
}

export function commentJson(comment: CommentIn, viewerId: string) {
  const mine = comment.author.id === viewerId;
  return {
    id: comment.id,
    clientId: comment.clientId,
    body: comment.body,
    createdAt: comment.createdAt,
    author: { id: comment.author.id, name: comment.author.name, role: comment.author.role },
    mine,
    canDelete: comment.canDelete,
    canReport: !mine,
  };
}

/** One post with its comments (oldest first) and who liked it */
export function postDetailJson(post: FeedPostIn, comments: CommentIn[], likers: { name: string }[], options: FeedJsonOptions) {
  return {
    post: feedPostJson(post, options),
    comments: comments.map((c) => commentJson(c, options.viewerId)),
    likedBy: likers.length > 0 ? likedByLabel(likers) : null,
  };
}

/**
 * Words for the app when UploadThing turns an upload down (POST /feed/uploads):
 * its messages are written for developers ("Invalid config: FileSizeMismatch").
 */
export function uploadErrorMessage(status: number, message: string | undefined): string {
  if (status === 403) return "You're not on that team.";
  const m = message ?? "";
  if (/FileSizeMismatch/i.test(m)) return "That file is too big. Photos can be up to 32 MB and videos up to 1 GB.";
  if (/FileCountMismatch/i.test(m)) return "That's too many files at once.";
  if (/FileType|UnknownFileType/i.test(m)) return "Only photos and videos can be posted.";
  return "That file couldn't be uploaded. Try again.";
}

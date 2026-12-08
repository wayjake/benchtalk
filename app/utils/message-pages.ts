// How much of a conversation is on screen. A thread opens with its newest
// FIRST_PAGE messages and loads PAGE more each time you scroll up to the top.
// The count lives in the URL (`?n=`) so the route's loader always sends every
// message on screen: polling, realtime and the optimistic reaction and delete
// overlays keep old messages current too, with no pages held in the browser.

export const FIRST_PAGE = 20;
export const PAGE = 10;
/** No more than this many are ever loaded at once */
export const MAX_SHOWN = 1000;

/** How many of the newest messages to show, from the URL's `n` */
export function shownCount(params: URLSearchParams): number {
  const n = Number(params.get("n"));
  if (!Number.isInteger(n) || n <= FIRST_PAGE) return FIRST_PAGE;
  return Math.min(n, MAX_SHOWN);
}

/** The URL's params with one more page asked for; null when no more can be */
export function withOlderPage(params: URLSearchParams): URLSearchParams | null {
  const now = shownCount(params);
  if (now >= MAX_SHOWN) return null;
  const next = new URLSearchParams(params);
  next.set("n", String(Math.min(now + PAGE, MAX_SHOWN)));
  return next;
}

/** A link within the conversation (open a thread with `thread`, or close it with null) that keeps what's loaded */
export function conversationSearch(params: URLSearchParams, thread: string | null): string {
  const next = new URLSearchParams();
  if (params.has("n")) next.set("n", String(shownCount(params)));
  if (thread) next.set("thread", thread);
  const search = next.toString();
  return search ? `?${search}` : "";
}

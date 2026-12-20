// A team's Home for staff (schedule.overview): what's in "Needs you", worded
// for the team's kind, and the JSON the apps get. The web's overview page and
// GET /api/v1/teams/:teamId/home both use these, so the rules live here once.
// Pure, unit tested.

import type { TeamWords } from "./team-words.ts";

export type OverviewTodo = {
  unreadThreads: { id: string; title: string; subtitle: string; preview: string | null; at: string | null }[];
  waiting: { id: string; subject: string; ask: string; awaiting: number; total: number }[];
  unmatched: number;
  notJoined: number;
  familyCount: number;
  missingEmail: number;
};

export type NeedsYouKind = "unread" | "moreUnread" | "announcement" | "unmatched" | "invite" | "missingEmail";

export type NeedsYouItem = {
  key: string;
  kind: NeedsYouKind;
  title: string;
  detail: string | null;
  /** Where it opens, under the team's base path ("" is the overview) */
  path: string;
  /** The conversation or announcement it's about */
  id: string | null;
};

/** At most this many unread threads are listed; the rest are one "N more unread" line */
export const UNREAD_SHOWN = 4;

type Words = Pick<TeamWords, "kind" | "family" | "families">;

export function needsYouItems(todo: OverviewTodo, w: Words): NeedsYouItem[] {
  const items: NeedsYouItem[] = todo.unreadThreads.slice(0, UNREAD_SHOWN).map((c) => ({
    key: `unread-${c.id}`,
    kind: "unread",
    title: `New from ${c.title}`,
    detail: c.preview ?? c.subtitle,
    path: `messages/${c.id}`,
    id: c.id,
  }));
  if (todo.unreadThreads.length > UNREAD_SHOWN) {
    items.push({ key: "unread-more", kind: "moreUnread", title: `${todo.unreadThreads.length - UNREAD_SHOWN} more unread`, detail: null, path: "messages?filter=unread", id: null });
  }
  for (const a of todo.waiting) {
    items.push({
      key: `ann-${a.id}`,
      kind: "announcement",
      title: a.subject,
      detail: `${a.awaiting} of ${a.total} ${a.total === 1 ? `${w.family} hasn't` : `${w.families} haven't`} ${a.ask === "ack" ? "said Got it" : "replied"}`,
      path: `announcements/${a.id}`,
      id: a.id,
    });
  }
  if (todo.unmatched > 0) {
    items.push({
      key: "unmatched",
      kind: "unmatched",
      title: `${todo.unmatched} ${todo.unmatched === 1 ? "email" : "emails"} to sort`,
      detail: "Came in by email from an address we don't know",
      path: "messages",
      id: null,
    });
  }
  if (todo.notJoined > 0) {
    items.push({
      key: "invite",
      kind: "invite",
      title: `${todo.notJoined} of ${todo.familyCount} ${w.families} aren't on the app`,
      detail: "They get messages by email but can't RSVP",
      path: "families",
      id: null,
    });
  }
  if (todo.missingEmail > 0) {
    const adult = w.kind === "adult";
    items.push({
      key: "missing",
      kind: "missingEmail",
      title: `${todo.missingEmail} ${todo.missingEmail === 1 ? "player has" : "players have"} ${adult ? "no email" : "no family email"}`,
      detail: adult ? "Add one so they get messages" : "Add one so their family gets messages",
      path: "families",
      id: null,
    });
  }
  return items;
}

/** How far the next game's lineup is: "Ready", "Not started", "2 of 4 quarters" */
export function lineupProgress(plannedQuarters: number[]) {
  const n = new Set(plannedQuarters.filter((q) => q >= 1 && q <= 4)).size;
  return n === 4 ? "Ready" : n === 0 ? "Not started" : `${n} of 4 quarters`;
}

export type HomeInput = {
  today: string;
  upcomingGames: { id: string; opponent: string | null; gameDate: string; gameTime: string | null; field: string | null; homeAway: string | null }[];
  /** HH:MM to arrive by for the next game; null when it has no arrival time */
  nextArriveBy: string | null;
  plannedQuarters: number[];
  roster: { id: string; name: string; jerseyNumber: number | null; profilePicture: string | null }[];
  totalGames: number;
  schedule: {
    key: string;
    type: string;
    id: string;
    title: string;
    date: string;
    time: string | null;
    endTime: string | null;
    location: string | null;
    arriveBy: string | null;
    counts: { yes: number; no: number; maybe: number; none: number };
  }[];
  todo: OverviewTodo;
};

const gameJson = (g: HomeInput["upcomingGames"][number]) => ({
  id: g.id,
  opponent: g.opponent,
  date: g.gameDate,
  time: g.gameTime,
  field: g.field,
  homeAway: g.homeAway === "away" ? "away" : g.homeAway === "home" ? "home" : null,
});

/**
 * GET /api/v1/teams/:teamId/home. Never a family's email: Needs you sends
 * counts and conversation titles. `webPath` opens the same thing on the web,
 * for what the app can't show yet.
 */
export function teamHomeJson(o: HomeInput, words: Words, teamCode: string) {
  const [next, ...later] = o.upcomingGames;
  const nextEvent = next ? o.schedule.find((e) => e.key === `game-${next.id}`) : undefined;
  const base = `/dashboard/team/${teamCode}`;
  return {
    today: o.today,
    nextGame: next
      ? { ...gameJson(next), arriveBy: o.nextArriveBy, lineup: lineupProgress(o.plannedQuarters), plannedQuarters: [...new Set(o.plannedQuarters)].sort(), rsvps: nextEvent?.counts ?? null }
      : null,
    laterGames: later.map(gameJson),
    hasPastGames: o.totalGames > 0,
    comingUp: o.schedule
      .filter((e) => e !== nextEvent)
      .map((e) => ({ key: e.key, type: e.type === "practice" ? "practice" : "game", id: e.id, title: e.title, date: e.date, time: e.time, endTime: e.endTime, location: e.location, arriveBy: e.arriveBy, rsvps: e.counts })),
    roster: o.roster.map((p) => ({ id: p.id, name: p.name, jerseyNumber: p.jerseyNumber })),
    needsYou: needsYouItems(o.todo, words).map(({ key, kind, title, detail, id, path }) => ({
      key,
      kind,
      title,
      detail,
      id,
      webPath: path ? `${base}/${path}` : base,
    })),
  };
}

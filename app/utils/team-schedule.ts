// The staff Schedule and event page as the apps get them (schedule.staff,
// schedule.event, schedule.jobs): GET /api/v1/teams/:teamId/schedule and
// GET /api/v1/teams/:teamId/events/:type/:id. The web pages (team.games.tsx,
// team.rsvps.tsx) load the same data (team-schedule.server.ts,
// staff-event.server.ts); this decides the order, what can still change, and
// the JSON, so the apps never re-derive those rules. Pure, unit tested.
//
// Part of API v1 (docs/api/v1/README.md): add fields, never rename or remove them.

import { gameNotesText } from "./game-notes.ts";
import type { JobView } from "./jobs.ts";
import type { RsvpCounts, RsvpStatus, ScheduleEvent } from "./schedule.ts";

type HomeAway = "home" | "away" | null;
const homeAway = (v: string | null): HomeAway => (v === "home" || v === "away" ? v : null);

export type ScheduleInput = {
  today: string;
  games: {
    id: string;
    opponent: string | null;
    gameDate: string;
    gameTime: string | null;
    field: string | null;
    homeAway: string | null;
    notes: string | null;
    familyNotes: string | null;
    arriveBy: string | null;
    tournamentId: string | null;
    status: string | null;
  }[];
  practices: {
    id: string;
    practiceDate: string;
    startTime: string | null;
    endTime: string | null;
    location: string | null;
    notes: string | null;
    arriveBy: string | null;
    seriesId: string | null;
    status: string | null;
  }[];
  counts: Record<string, RsvpCounts>;
  expenses: Record<string, { itemId: string; name: string; cents: number }[]>;
  jobs: Record<string, JobView[]>;
  tournaments: { id: string; name: string; startDate: string; endDate: string; location: string | null }[];
};

/** One job, as a line on the Schedule: who has it and how many spots are open */
const jobLine = (j: JobView) => ({ id: j.id, title: j.title, holders: j.holders.map((h) => h.label), openSpots: Math.max(0, j.spots - j.holders.length) });

/**
 * The Schedule: `upcoming` is games and practices from today on with the
 * tournaments not over yet, in the web's order (a tournament sits above its
 * first day's games, or at the top once it's under way); `past` is the games
 * before today, the most recent first.
 */
export function teamScheduleJson(s: ScheduleInput, teamCode: string) {
  const base = `/dashboard/team/${teamCode}`;
  const tournamentName = new Map(s.tournaments.map((t) => [t.id, t.name]));

  const gameEvent = (g: ScheduleInput["games"][number]) => {
    const key = `game-${g.id}`;
    const cancelled = g.status === "cancelled";
    return {
      key,
      type: "game" as const,
      id: g.id,
      date: g.gameDate,
      time: g.gameTime,
      endTime: null,
      title: g.opponent ? `vs ${g.opponent}` : "Game",
      location: g.field,
      homeAway: homeAway(g.homeAway),
      arriveBy: g.arriveBy,
      cancelled,
      weekly: false,
      familyNotes: g.familyNotes,
      /** The coach's own notes: staff only, never sent to families */
      coachNotes: gameNotesText(g.notes) || null,
      tournament: g.tournamentId && tournamentName.has(g.tournamentId) ? { id: g.tournamentId, name: tournamentName.get(g.tournamentId)! } : null,
      rsvps: cancelled ? null : (s.counts[key] ?? null),
      jobs: (s.jobs[key] ?? []).map(jobLine),
      expenses: s.expenses[key] ?? [],
      webPath: `${base}/rsvps/game/${g.id}`,
      editPath: `${base}/games/${g.id}/edit`,
      lineupPath: `${base}/games/${g.id}/lineup`,
    };
  };

  const practiceEvent = (p: ScheduleInput["practices"][number]) => {
    const key = `practice-${p.id}`;
    const cancelled = p.status === "cancelled";
    return {
      key,
      type: "practice" as const,
      id: p.id,
      date: p.practiceDate,
      time: p.startTime,
      endTime: p.endTime,
      title: "Practice",
      location: p.location,
      homeAway: null,
      arriveBy: p.arriveBy,
      cancelled,
      weekly: p.seriesId !== null,
      familyNotes: p.notes,
      coachNotes: null,
      tournament: null,
      rsvps: cancelled ? null : (s.counts[key] ?? null),
      jobs: (s.jobs[key] ?? []).map(jobLine),
      expenses: [],
      webPath: `${base}/rsvps/practice/${p.id}`,
      editPath: `${base}/practices/${p.id}/edit`,
      lineupPath: null,
    };
  };

  type Item =
    | { kind: "event"; date: string; time: string; event: ReturnType<typeof gameEvent> | ReturnType<typeof practiceEvent> }
    | { kind: "tournament"; date: string; time: string; tournament: ScheduleInput["tournaments"][number] & { games: number; webPath: string } };

  const items: Item[] = [
    ...s.games.filter((g) => g.gameDate >= s.today).map((g): Item => ({ kind: "event", date: g.gameDate, time: g.gameTime ?? "99", event: gameEvent(g) })),
    ...s.practices.filter((p) => p.practiceDate >= s.today).map((p): Item => ({ kind: "event", date: p.practiceDate, time: p.startTime ?? "99", event: practiceEvent(p) })),
    ...s.tournaments
      .filter((t) => t.endDate >= s.today)
      .map((t): Item => ({
        kind: "tournament",
        date: t.startDate < s.today ? s.today : t.startDate,
        time: "",
        tournament: { ...t, games: s.games.filter((g) => g.tournamentId === t.id).length, webPath: `${base}/tournaments/${t.id}` },
      })),
  ].sort((a, b) => a.date.localeCompare(b.date) || a.time.localeCompare(b.time));

  return {
    today: s.today,
    upcoming: items.map(({ date: _d, time: _t, ...rest }) => rest),
    past: s.games
      .filter((g) => g.gameDate < s.today)
      .reverse()
      .map((g) => {
        const e = gameEvent(g);
        return { key: e.key, id: e.id, date: e.date, time: e.time, title: e.title, location: e.location, homeAway: e.homeAway, coachNotes: e.coachNotes, lineupPath: e.lineupPath };
      }),
    webPaths: {
      addGame: `${base}/games/new`,
      addPractice: `${base}/practices/new`,
      addTournament: `${base}/tournaments/new`,
      jobsByFamily: `${base}/jobs`,
    },
  };
}

export type StaffEventInput = {
  event: ScheduleEvent;
  today: string;
  players: { id: string; name: string; jerseyNumber: number | null; status: RsvpStatus | null; respondedBy: string | null; familyLinked: boolean }[];
  jobs: JobView[];
  familyOptions: { value: string; label: string }[];
  staffOptions: { value: string; label: string }[];
};

const RSVP_ORDER: (RsvpStatus | "none")[] = ["yes", "maybe", "no", "none"];

/**
 * The event page for staff. `canAnswer` (RSVPs, Remind) and `canRemindJobs`
 * are false once the event is past or cancelled; jobs can still be corrected
 * then, so the season's record stays right. `assignable` is who a job can be
 * given to: families on the team that day, then staff. Never a family's email.
 */
export function staffEventJson(s: StaffEventInput, teamCode: string) {
  const e = s.event;
  const open = !e.cancelled && e.date >= s.today;
  const counts: RsvpCounts = { yes: 0, no: 0, maybe: 0, none: 0 };
  for (const p of s.players) counts[p.status ?? "none"]++;
  const rank = (p: StaffEventInput["players"][number]) => RSVP_ORDER.indexOf(p.status ?? "none");
  return {
    today: s.today,
    event: {
      key: e.key,
      type: e.type,
      id: e.id,
      date: e.date,
      time: e.time,
      endTime: e.endTime,
      title: e.title,
      location: e.location,
      homeAway: e.homeAway,
      arriveBy: e.arriveBy,
      cancelled: e.cancelled,
      notes: e.notes,
      tournament: e.tournament,
    },
    canAnswer: open,
    canRemindJobs: open,
    rsvps: counts,
    /** Going, then Maybe, then Can't go, then no reply; by name within each */
    players: [...s.players]
      .sort((a, b) => rank(a) - rank(b))
      .map((p) => ({ id: p.id, name: p.name, jerseyNumber: p.jerseyNumber, status: p.status, answeredBy: p.respondedBy, onApp: p.familyLinked })),
    jobs: s.jobs.map((j) => ({
      id: j.id,
      title: j.title,
      details: j.details,
      timing: j.timing,
      mode: j.mode,
      spots: j.spots,
      openSpots: Math.max(0, j.spots - j.holders.length),
      holders: j.holders.map((h) => ({ signupId: h.signupId, kind: h.kind, label: h.label })),
    })),
    assignable: [
      ...s.familyOptions.map((f) => ({ key: f.value, kind: "family" as const, label: f.label })),
      ...s.staffOptions.map((m) => ({ key: m.value, kind: "staff" as const, label: m.label })),
    ],
    webPath: `/dashboard/team/${teamCode}/rsvps/${e.type}/${e.id}`,
  };
}

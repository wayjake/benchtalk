// The family schedule as the native apps get it (GET /api/v1/family/schedule).
// Pure and unit tested (family-schedule.test.ts): it takes what the web's
// family schedule loads (utils/family-schedule.server.ts) and decides, per
// event, which kids answer, what changed, and which jobs this family can take
// or give back, so the apps never re-derive those rules.
//
// The shape is part of API v1 (docs/api/v1/README.md): add fields, never
// rename or remove them.

import type { ChangeMarks } from "./event-changes.ts";
import type { JobView } from "./jobs.ts";
import type { RsvpStatus, ScheduleEvent } from "./schedule.ts";
import { withinCutoff } from "./guests.ts";
import { isOver, type Clock } from "./event-end.ts";

type TeamKind = "youth" | "adult";

export type ScheduleKid = {
  playerId: string;
  name: string;
  teamId: string;
  teamCode: string;
  teamName: string;
  teamKind: TeamKind;
  guestUntil: string | null;
};

export type ScheduleAnswer = {
  playerId: string;
  eventType: "game" | "practice";
  eventId: string;
  status: RsvpStatus;
  respondedBy: string;
};

export type ScheduleTournament = {
  id: string;
  teamId: string;
  name: string;
  startDate: string;
  endDate: string;
  location: string | null;
  notes: string | null;
};

/**
 * One detail changed since families last planned around it. `was` is the
 * earlier value, and null means there wasn't one (no place, no arrival time).
 * For `time`, `was` is the start and `wasEnd` the end (practices).
 */
export type ChangeJson =
  | { field: "date"; was: string }
  | { field: "time"; was: string | null; wasEnd: string | null }
  | { field: "location"; was: string | null }
  | { field: "arriveBy"; was: string | null };

export type JobJson = {
  id: string;
  title: string;
  details: string | null;
  timing: "before" | "during" | "after" | null;
  mode: "volunteer" | "assigned";
  spots: number;
  openSpots: number;
  holders: { signupId: string; label: string; mine: boolean }[];
  /** "I'll do it": a volunteer job with a spot open, not already theirs, event still ahead */
  canTake: boolean;
  /** "Can't do it": theirs, event still ahead */
  canGiveBack: boolean;
};

export type EventJson = {
  key: string;
  type: "game" | "practice";
  id: string;
  teamId: string;
  date: string;
  time: string | null;
  endTime: string | null;
  title: string;
  location: string | null;
  homeAway: "home" | "away" | null;
  notes: string | null;
  arriveBy: string | null;
  cancelled: boolean;
  tournament: { id: string; name: string } | null;
  /** RSVPs and job spots can still change: not cancelled and not in the past */
  canAnswer: boolean;
  /** The family's players on this event (a guest's stop after their last day), each with their answer */
  players: { playerId: string; answer: { status: RsvpStatus; byMe: boolean; byName: string | null } | null }[];
  changes: ChangeJson[];
  jobs: JobJson[];
};

export type FamilyScheduleJson = {
  /** The server's today (the app's time zone), YYYY-MM-DD: Today/Tomorrow and canAnswer use it */
  today: string;
  kids: ScheduleKid[];
  guestTeams: { teamId: string; teamName: string; lastDay: string }[];
  tournaments: (ScheduleTournament & { games: number })[];
  events: EventJson[];
  /** The game shown as Next game: the first one not cancelled and not over yet (a game today stays until it ends). Null when none */
  nextGameKey: string | null;
};

export function changesJson(marks: ChangeMarks | undefined): ChangeJson[] {
  if (!marks) return [];
  const out: ChangeJson[] = [];
  if (marks.date !== undefined) out.push({ field: "date", was: marks.date });
  if (marks.time !== undefined) out.push({ field: "time", was: marks.time.start, wasEnd: marks.time.end });
  if ("location" in marks) out.push({ field: "location", was: marks.location ?? null });
  if ("arriveBy" in marks) out.push({ field: "arriveBy", was: marks.arriveBy ?? null });
  return out;
}

export function jobJson(job: JobView, myPlayerIds: Set<string>, canChange: boolean, canSignUp: boolean): JobJson {
  const mine = job.holders.find((h) => h.playerId !== null && myPlayerIds.has(h.playerId));
  const openSpots = Math.max(0, job.spots - job.holders.length);
  return {
    id: job.id,
    title: job.title,
    details: job.details,
    timing: job.timing,
    mode: job.mode,
    spots: job.spots,
    openSpots,
    holders: job.holders.map((h) => ({ signupId: h.signupId, label: h.label, mine: h === mine })),
    canTake: canChange && canSignUp && !mine && job.mode === "volunteer" && openSpots > 0,
    canGiveBack: canChange && Boolean(mine),
  };
}

export function familyScheduleJson(input: {
  today: string;
  userId: string;
  kids: ScheduleKid[];
  events: ScheduleEvent[];
  answers: ScheduleAnswer[];
  /** First names of the other people who answered, by user id */
  responderNames: Map<string, string | null>;
  jobs: Record<string, JobView[]>;
  /** Their kids and the kids' siblings: a spot held under any of them is theirs */
  myPlayerIds: string[];
  changes: Record<string, ChangeMarks>;
  tournaments: ScheduleTournament[];
  guestTeams: { teamId: string; teamName: string; lastDay: string }[];
  /** The app's wall clock (nowInZone), for which game is next */
  now: Clock;
  /** Each team's format ("9v9"), for how long its games run */
  formats: Record<string, string | null>;
}): FamilyScheduleJson {
  const { today, userId, kids } = input;
  const mineSet = new Set(input.myPlayerIds);
  const answerKey = (playerId: string, type: string, id: string) => `${playerId}:${type}:${id}`;
  const answers = new Map(input.answers.map((a) => [answerKey(a.playerId, a.eventType, a.eventId), a]));

  const events = input.events.map((e): EventJson => {
    const players = kids.filter((k) => k.teamId === e.teamId && withinCutoff(e.date, k.guestUntil));
    const canAnswer = !e.cancelled && e.date >= today;
    return {
      key: e.key,
      type: e.type,
      id: e.id,
      teamId: e.teamId,
      date: e.date,
      time: e.time,
      endTime: e.endTime,
      title: e.title,
      location: e.location,
      homeAway: e.homeAway,
      notes: e.notes,
      arriveBy: e.arriveBy,
      cancelled: e.cancelled,
      tournament: e.tournament,
      canAnswer,
      players: players.map((k) => {
        const a = answers.get(answerKey(k.playerId, e.type, e.id));
        return {
          playerId: k.playerId,
          answer: a
            ? { status: a.status, byMe: a.respondedBy === userId, byName: a.respondedBy === userId ? null : (input.responderNames.get(a.respondedBy) ?? null) }
            : null,
        };
      }),
      changes: e.cancelled ? [] : changesJson(input.changes[e.key]),
      jobs: (input.jobs[e.key] ?? []).map((j) => jobJson(j, mineSet, canAnswer, players.length > 0)),
    };
  });

  return {
    today,
    kids,
    guestTeams: input.guestTeams,
    tournaments: input.tournaments.map((t) => ({ ...t, games: input.events.filter((e) => e.tournament?.id === t.id).length })),
    events,
    nextGameKey: input.events.find((e) => e.type === "game" && !e.cancelled && !isOver(e, input.formats[e.teamId], input.now))?.key ?? null,
  };
}

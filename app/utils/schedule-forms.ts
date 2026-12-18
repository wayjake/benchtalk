// Adding and editing games, practices and tournaments (schedule.staff): the
// form rules shared by the web's forms (team.games-new.tsx, team.games.edit.tsx,
// team.practices-new.tsx, team.practices.edit.tsx) and the apps' JSON API
// (/api/v1/teams/:teamId/games, /practices, /tournaments), and the JSON the
// apps get for those forms. Pure, unit tested.
//
// Part of API v1 (docs/api/v1/README.md): add fields, never rename or remove them.

import { addDays, dayOfWeek } from "./dates.ts";
import { eventArriveOptions, readEventArrive } from "./arrival.ts";
import { tournamentDates, MAX_DAYS, NAME_MAX, NOTES_MAX } from "./tournaments.ts";
import { teamWords, type TeamKind } from "./team-words.ts";

/** A form's fields: FormData on the web, the app's JSON through jsonForm */
export type FormLike = { get(name: string): unknown; getAll?(name: string): unknown[] };

const text = (form: FormLike, key: string) => {
  const v = form.get(key);
  return typeof v === "string" ? v.trim() : "";
};
const isDate = (v: string) => /^\d{4}-\d{2}-\d{2}$/.test(v);
const isTime = (v: string) => /^\d{2}:\d{2}$/.test(v);

/**
 * The app's JSON body as a form: strings as they are, numbers as text, true
 * as "1" (a ticked box), false, null and missing as nothing, arrays for getAll.
 */
export function jsonForm(values: Record<string, unknown>): FormLike {
  const one = (v: unknown) =>
    v === undefined || v === null || v === false ? null : v === true ? "1" : typeof v === "string" ? v : typeof v === "number" ? String(v) : null;
  return {
    get: (name) => one(values[name]),
    getAll: (name) => {
      const v = values[name];
      return (Array.isArray(v) ? v : v === undefined ? [] : [v]).map(one).filter((x) => x !== null);
    },
  };
}

/** How early to arrive as the app sends it (null = the team default, 0 = none) in the form's words ("" = default) */
export const arriveField = (minutes: number | null | undefined) => (minutes === null || minutes === undefined ? "" : String(minutes));

// Games

export const FAMILY_NOTES_MAX = 1000;

export type GameFormValues = {
  opponent: string;
  gameDate: string;
  gameTime: string | null;
  field: string | null;
  homeAway: "home" | "away";
  familyNotes: string | null;
  arriveMinutes: number | null;
};

/**
 * A game's fields, checked. The coach's notes come back separately because
 * they're merged into the JSON in games.notes (see game-notes.ts), keeping
 * the lineup planner's saved formations.
 */
export function readGameForm(form: FormLike): { error: string } | { values: GameFormValues; notesText: string } {
  const opponent = text(form, "opponent");
  const gameDate = text(form, "gameDate");
  const gameTime = text(form, "gameTime");
  const homeAway = text(form, "homeAway");

  if (!opponent) return { error: "Opponent is required" };
  if (!isDate(gameDate)) return { error: "Game date is required" };
  if (gameTime && !isTime(gameTime)) return { error: "Game time must look like 09:30" };
  if (homeAway !== "home" && homeAway !== "away") return { error: "Home/Away selection is required" };
  const arriveMinutes = readEventArrive(form.get("arriveMinutes"));
  if (arriveMinutes === undefined) return { error: "Pick when to arrive" };

  return {
    values: {
      opponent,
      gameDate,
      gameTime: gameTime || null,
      field: text(form, "field") || null,
      homeAway,
      familyNotes: text(form, "familyNotes").slice(0, FAMILY_NOTES_MAX) || null,
      arriveMinutes,
    },
    notesText: text(form, "notes"),
  };
}

// Practices

export const MAX_SERIES_PRACTICES = 80;
export const PRACTICE_LOCATION_MAX = 200;
export const PRACTICE_NOTES_MAX = 1000;

export type PracticeDetails = {
  startTime: string | null;
  endTime: string | null;
  location: string | null;
  notes: string | null;
  arriveMinutes: number | null; // stored value: null = team default, 0 = none
};

/** Time, place, notes and arrival: the same on a new practice, an edit and a series */
export function readPracticeDetails(form: FormLike): { error: string } | { values: PracticeDetails } {
  const startTime = text(form, "startTime");
  const endTime = text(form, "endTime");
  if (startTime && !isTime(startTime)) return { error: "Start time must look like 17:30" };
  if (endTime && !isTime(endTime)) return { error: "End time must look like 19:00" };
  if (endTime && !startTime) return { error: "Add a start time too" };
  if (startTime && endTime && endTime <= startTime) return { error: "End time must be after the start time" };
  const arriveMinutes = readEventArrive(form.get("arriveMinutes"));
  if (arriveMinutes === undefined) return { error: "Pick when to arrive" };
  return {
    values: {
      startTime: startTime || null,
      endTime: endTime || null,
      location: text(form, "location").slice(0, PRACTICE_LOCATION_MAX) || null,
      notes: text(form, "notes").slice(0, PRACTICE_NOTES_MAX) || null,
      arriveMinutes,
    },
  };
}

// Every date from start to end (inclusive) that falls on one of the weekdays
export function seriesDates(startDate: string, endDate: string, weekdays: number[]) {
  const days = new Set(weekdays);
  const dates: string[] = [];
  for (let d = startDate; d <= endDate && dates.length <= MAX_SERIES_PRACTICES; d = addDays(d, 1)) {
    if (days.has(dayOfWeek(d))) dates.push(d);
  }
  return dates;
}

/**
 * Which days a new practice is on: `repeat` "once" (startDate) or "weekly"
 * (`weekday` 0 = Sunday to 6, from startDate through endDate).
 */
export function readPracticeDates(
  form: FormLike
): { error: string } | { repeat: boolean; dates: string[]; weekdays: number[] } {
  const repeat = text(form, "repeat") === "weekly";
  const startDate = text(form, "startDate");
  if (!isDate(startDate)) return { error: repeat ? "Pick the first week's date" : "Pick a date" };
  if (!repeat) return { repeat, dates: [startDate], weekdays: [] };

  const endDate = text(form, "endDate");
  const weekdays = [...new Set((form.getAll?.("weekday") ?? []).map(Number).filter((d) => Number.isInteger(d) && d >= 0 && d <= 6))];
  if (weekdays.length === 0) return { error: "Pick at least one day of the week" };
  if (!isDate(endDate)) return { error: "Pick the last date for this schedule" };
  if (endDate < startDate) return { error: "The last date must be after the first" };
  const dates = seriesDates(startDate, endDate, weekdays);
  if (dates.length === 0) return { error: "None of those days fall between the two dates" };
  if (dates.length > MAX_SERIES_PRACTICES) return { error: `That's more than ${MAX_SERIES_PRACTICES} practices. Pick a shorter range.` };
  return { repeat, dates, weekdays };
}

// The cancel and restore notice

export const NOTICE_TITLE_MAX = 60;
export const NOTICE_BODY_MAX = 240;

/** The words the cancel or restore sheet starts with; staff can change them */
export function practiceStatusNotice(restoring: boolean, summary: string) {
  return restoring
    ? { title: "Practice is back on", body: `Practice on ${summary} is back on.` }
    : { title: "Practice cancelled", body: `Practice on ${summary} is cancelled.` };
}

/** The notice staff wrote, checked. With notify off nothing is needed. */
export function readStatusNotice(form: FormLike, familiesWord: string): { error: string } | { notify: boolean; title: string; body: string } {
  const notify = text(form, "notify") === "1";
  const title = text(form, "title").replace(/\s+/g, " ");
  const body = text(form, "body");
  if (notify && (!title || !body)) return { error: `Write a title and a message, or untick Notify ${familiesWord}` };
  if (title.length > NOTICE_TITLE_MAX || body.length > NOTICE_BODY_MAX) {
    return { error: `Keep the title under ${NOTICE_TITLE_MAX} characters and the message under ${NOTICE_BODY_MAX}` };
  }
  return { notify, title, body };
}

// Who a change notification reaches, in the web's words (NotifyChangeBox)

export type Reach = { parents: number; withPush: number };

export function notifyChangeHint(reach: Reach, kind: TeamKind) {
  const w = teamWords(kind);
  const missing = reach.parents - reach.withPush;
  const who =
    reach.withPush === 0
      ? `. No ${w.parents} have notifications on yet.`
      : ` and sends a notification to ${reach.withPush} ${reach.withPush === 1 ? w.parent : w.parents}.${missing > 0 ? ` ${missing} without notifications on will see it in the chat and on their schedule.` : ""}`;
  return `Posts it in the team chat${who} A new date, time, place or arrival time shows on their schedule with the old one crossed out. Leave it off for small fixes.`;
}

/** The cancel or restore sheet's line under Notify */
export function statusNotifyHint(reach: Reach, kind: TeamKind) {
  const w = teamWords(kind);
  const missing = reach.parents - reach.withPush;
  return reach.withPush === 0
    ? `Posts it in the team chat. No ${w.parents} have notifications on yet.`
    : `Posts it in the team chat and sends a notification to ${reach.withPush} ${reach.withPush === 1 ? w.parent : w.parents} with notifications on.${missing > 0 ? ` ${missing} without them will see it in the chat and on the schedule.` : ""}`;
}

// The JSON the apps get

/** The Arrive picker: the team default first, then none, then each choice. `minutes` null = the team default. */
export function arriveOptionsJson(teamDefault: number | null, current: number | null) {
  return eventArriveOptions(teamDefault, current).map((o) => ({ minutes: o.value === "" ? null : Number(o.value), label: o.label }));
}

export type TournamentChoice = { id: string; name: string; startDate: string; endDate: string };

const tournamentChoiceJson = (t: TournamentChoice) => ({ id: t.id, name: t.name, startDate: t.startDate, endDate: t.endDate, dates: tournamentDates(t) });

export type GameRow = {
  id: string;
  opponent: string | null;
  gameDate: string;
  gameTime: string | null;
  field: string | null;
  homeAway: string | null;
  familyNotes: string | null;
  arriveMinutes: number | null;
  tournamentId: string | null;
  status: string | null;
};

/**
 * The game form: GET /teams/:teamId/games/new (game null, `picked` from
 * ?tournament=) and GET /teams/:teamId/games/:gameId. `values` are what the
 * form starts with; `arriveMinutes` is the game's own choice (null follows the
 * team default), never the resolved time, so saving keeps it following.
 */
export function gameFormJson(s: {
  kind: TeamKind;
  game: GameRow | null;
  coachNotes: string;
  gameArriveDefault: number | null;
  tournaments: TournamentChoice[];
  picked?: { id: string; startDate: string } | null;
  reach?: Reach;
}) {
  const g = s.game;
  return {
    id: g?.id ?? null,
    values: {
      opponent: g?.opponent ?? "",
      date: g?.gameDate ?? s.picked?.startDate ?? null,
      time: g?.gameTime ?? null,
      homeAway: g?.homeAway === "home" || g?.homeAway === "away" ? g.homeAway : null,
      field: g?.field ?? null,
      familyNotes: g?.familyNotes ?? null,
      coachNotes: g ? s.coachNotes || null : null,
      arriveMinutes: g?.arriveMinutes ?? null,
      // A picked tournament that's over isn't offered, as on the web
      tournamentId: g ? g.tournamentId : s.tournaments.some((t) => t.id === s.picked?.id) ? s.picked!.id : null,
    },
    cancelled: g?.status === "cancelled",
    arriveOptions: arriveOptionsJson(s.gameArriveDefault, g?.arriveMinutes ?? null),
    /** Not over yet, plus the one it's in. Empty: leave the picker off. */
    tournaments: s.tournaments.map(tournamentChoiceJson),
    /** Editing only, and never for a cancelled game: Notify families about this change */
    notify: g && g.status !== "cancelled" && s.reach ? { hint: notifyChangeHint(s.reach, s.kind) } : null,
    limits: { familyNotes: FAMILY_NOTES_MAX },
  };
}

export type PracticeRow = {
  id: string;
  practiceDate: string;
  startTime: string | null;
  endTime: string | null;
  location: string | null;
  notes: string | null;
  arriveMinutes: number | null;
  seriesId: string | null;
  status: string | null;
};

/**
 * The practice form: GET /teams/:teamId/practices/new (practice null) and
 * GET /teams/:teamId/practices/:practiceId. A new one starts weekly on
 * Tuesdays and Thursdays, 5:30 to 7:00 PM, from today for eight weeks, as the
 * web's form does. `laterInSeries` is how many later practices "Also change
 * the later ones" and "Delete this and later" reach (0: don't offer them).
 */
export function practiceFormJson(s: {
  kind: TeamKind;
  practice: PracticeRow | null;
  today: string;
  practiceArriveDefault: number | null;
  /** This practice and the later ones in its series */
  following?: number;
  summary?: string;
  reach?: Reach;
}) {
  const p = s.practice;
  const cancelled = p?.status === "cancelled";
  const laterInSeries = p?.seriesId && (s.following ?? 0) > 1 ? (s.following ?? 0) - 1 : 0;
  return {
    id: p?.id ?? null,
    values: {
      date: p?.practiceDate ?? s.today,
      startTime: p ? p.startTime : "17:30",
      endTime: p ? p.endTime : "19:00",
      location: p?.location ?? null,
      notes: p?.notes ?? null,
      arriveMinutes: p?.arriveMinutes ?? null,
    },
    /** A new practice only: the weekly series it starts as */
    series: p ? null : { repeat: "weekly" as const, weekdays: [2, 4], endDate: addDays(s.today, 8 * 7 - dayOfWeek(s.today)), max: MAX_SERIES_PRACTICES },
    cancelled,
    weekly: Boolean(p?.seriesId),
    laterInSeries,
    arriveOptions: arriveOptionsJson(s.practiceArriveDefault, p?.arriveMinutes ?? null),
    notify: p && !cancelled && s.reach ? { hint: notifyChangeHint(s.reach, s.kind) } : null,
    /** Cancel (or Restore, when cancelled): the sheet's starting words and who it reaches */
    statusChange:
      p && s.summary !== undefined && s.reach
        ? {
            to: cancelled ? ("scheduled" as const) : ("cancelled" as const),
            ...practiceStatusNotice(cancelled, s.summary),
            notifyByDefault: s.reach.parents > 0,
            hint: statusNotifyHint(s.reach, s.kind),
            summary: s.summary,
          }
        : null,
    limits: { location: PRACTICE_LOCATION_MAX, notes: PRACTICE_NOTES_MAX, noticeTitle: NOTICE_TITLE_MAX, noticeBody: NOTICE_BODY_MAX },
  };
}

/** The limits the tournament form checks (tournaments.ts) */
export const tournamentLimits = { name: NAME_MAX, notes: NOTES_MAX, days: MAX_DAYS };

/**
 * A tournament's page: GET /teams/:teamId/tournaments/:id. Its games, the
 * details to edit, and its files on the web (schedule.tournament-files).
 */
export function tournamentPageJson(s: {
  teamCode: string;
  tournament: { id: string; name: string; startDate: string; endDate: string; location: string | null; notes: string | null };
  games: { id: string; opponent: string | null; gameDate: string; gameTime: string | null; field: string | null; status: string | null }[];
  files: number;
}) {
  const t = s.tournament;
  return {
    tournament: { id: t.id, name: t.name, startDate: t.startDate, endDate: t.endDate, dates: tournamentDates(t), location: t.location, notes: t.notes },
    games: s.games.map((g) => ({
      id: g.id,
      title: g.opponent ? `vs ${g.opponent}` : "Game",
      opponent: g.opponent,
      date: g.gameDate,
      time: g.gameTime,
      location: g.field,
      cancelled: g.status === "cancelled",
    })),
    files: s.files,
    limits: tournamentLimits,
    webPath: `/dashboard/team/${s.teamCode}/tournaments/${t.id}`,
  };
}

/** What a tournament edit tells staff: the games that left it because they're not on its days any more */
export function tournamentMovedNote(moved: number) {
  if (moved === 0) return null;
  return `${moved === 1 ? "1 game isn't" : `${moved} games aren't`} on the new days any more, so ${moved === 1 ? "it's" : "they're"} no longer part of it.`;
}

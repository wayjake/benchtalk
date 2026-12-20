// When a game or practice is over, so "Next game" moves on once it ends
// instead of staying put until midnight. Pure, unit tested.
//
// Dates and times are the app's wall clock ("YYYY-MM-DD", "HH:MM" in
// APP_TIME_ZONE); `now` is that clock too (nowInZone in dates.ts).

import { addMinutes } from "./ical.ts";

/** Games have no end time. Roughly an AYSO game plus halftime at each format */
export const GAME_MINUTES: Record<string, number> = { "7v7": 60, "9v9": 75, "11v11": 90 };
export const PRACTICE_MINUTES = 60;

export type Clock = { date: string; time: string };

type Timed = { type: "game" | "practice"; date: string; time: string | null; endTime: string | null };

/** When it ends: its own end time if after the start, else the start plus its usual length. Null without a start time */
export function eventEnd(event: Timed, format: string | null | undefined): Clock | null {
  if (!event.time) return null;
  if (event.endTime && event.endTime > event.time) return { date: event.date, time: event.endTime };
  const minutes = event.type === "game" ? (GAME_MINUTES[format ?? ""] ?? 60) : PRACTICE_MINUTES;
  return addMinutes(event.date, event.time, minutes);
}

/** Over once it has ended; one with no start time is over once its day is */
export function isOver(event: Timed, format: string | null | undefined, now: Clock) {
  const end = eventEnd(event, format);
  if (!end) return event.date < now.date;
  return end.date < now.date || (end.date === now.date && end.time <= now.time);
}

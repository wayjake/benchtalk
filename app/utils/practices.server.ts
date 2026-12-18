import { db, practices, rsvps } from "~/db";
import { and, eq, inArray } from "drizzle-orm";
import { formatGameDate, formatTimeRange } from "~/utils/dates";
import { deleteJobsForEvents } from "~/utils/jobs.server";
import { deleteChangesForEvents } from "~/utils/event-changes.server";
export { describePractice } from "~/utils/schedule";
export { MAX_SERIES_PRACTICES, seriesDates } from "~/utils/schedule-forms";

const DAY_NAMES = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];

// "Tue & Thu 5:30 – 7:00 PM, Nov 24 – Dec 17"
export function describeSeries(weekdays: number[], dates: string[], startTime: string | null, endTime: string | null) {
  const days = [...weekdays].sort().map((d) => DAY_NAMES[d]).join(" & ");
  const time = formatTimeRange(startTime, endTime);
  const short = (iso: string) => formatGameDate(iso, { month: "short", day: "numeric" });
  const range = dates.length > 1 ? `${short(dates[0])} – ${short(dates[dates.length - 1])}` : short(dates[0]);
  return [days, time].filter(Boolean).join(" ") + `, ${range}`;
}

// Deletes practices with their RSVPs, jobs and notified changes
export async function deletePractices(teamId: string, ids: string[]) {
  if (ids.length === 0) return;
  await deleteJobsForEvents(teamId, "practice", ids);
  await deleteChangesForEvents(teamId, "practice", ids);
  await db.delete(rsvps).where(and(eq(rsvps.eventType, "practice"), inArray(rsvps.eventId, ids)));
  await db.delete(practices).where(and(eq(practices.teamId, teamId), inArray(practices.id, ids)));
}

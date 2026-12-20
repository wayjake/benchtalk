import { inArray } from "drizzle-orm";
import { db, teams, users } from "~/db";
import { getCoachUserIds, type Kid } from "~/utils/family.server";
import { getEvents, getRsvps, getTeamEvent, setRsvp } from "~/utils/schedule.server";
import { eventDayPhrase, eventPhrase, isRsvpStatus, type RsvpStatus } from "~/utils/schedule";
import { clipEvents, clipTournaments, cutoffsByTeam, withinCutoff } from "~/utils/guests";
import { nowInZone, todayISO } from "~/utils/dates";
import { sendPush } from "~/utils/push.server";
import { teamPath } from "~/utils/team-path";
import { alertJobGivenBack, getJob, getSignup, jobsByEvent, releaseSpot, takeSpot, teamFamilies } from "~/utils/jobs.server";
import { changeMarksFor } from "~/utils/event-changes.server";
import { getTournaments } from "~/utils/tournaments.server";
import { jobJson, type JobJson } from "~/utils/family-schedule";

// The family schedule's data and its three actions (answer an RSVP, take a job
// spot, give one back), shared by the web page (routes/family._index.tsx) and
// the native apps' API (routes/api.v1.family.schedule.ts, api.v1.rsvps.ts,
// api.v1.jobs.spots*.ts), so both check the same rules. Kids come from
// getKids, which already leaves out guests past their last day.

/** Everything the family schedule shows from today on, for every team the family has kids on */
export async function loadFamilySchedule(userId: string, kids: Kid[]) {
  const teamIds = [...new Set(kids.map((k) => k.teamId))];
  const now = nowInZone();
  const today = now.date;
  // A guest family sees nothing after their guest's last day (guests.ts)
  const cutoffs = cutoffsByTeam(kids);
  const events = clipEvents(await getEvents(teamIds, { from: today }), cutoffs);
  const guestTeams = [...cutoffs].flatMap(([teamId, lastDay]) =>
    lastDay ? [{ teamId, teamName: kids.find((k) => k.teamId === teamId)!.teamName, lastDay }] : []
  );
  const answers = await getRsvps(teamIds, kids.map((k) => k.playerId));
  // Who answered, so a family can see it was the other parent (or a coach), not a default
  const responderIds = [...new Set(answers.map((r) => r.respondedBy).filter((id) => id !== userId))];
  const responders = responderIds.length
    ? await db.select({ id: users.id, name: users.name }).from(users).where(inArray(users.id, responderIds))
    : [];
  const responderNames = new Map(responders.map((r) => [r.id, r.name?.trim().split(" ")[0] || null]));
  const families = await teamFamilies(teamIds);
  const allJobs = await jobsByEvent(teamIds, families);
  const jobs = Object.fromEntries(events.filter((e) => allJobs[e.key]).map((e) => [e.key, allJobs[e.key]]));
  // Their kids and the kids' siblings: a spot held under any of them is theirs
  const myPlayerIds = [...new Set(kids.flatMap((k) => families.get(k.playerId)?.playerIds ?? [k.playerId]))];
  const tournaments = clipTournaments(await getTournaments(teamIds, { from: today }), cutoffs).map((t) => ({
    id: t.id,
    teamId: t.teamId,
    name: t.name,
    startDate: t.startDate,
    endDate: t.endDate,
    location: t.location,
    notes: t.notes,
  }));

  // How long each team's games run, so Next game moves on once one is over
  const formatRows = teamIds.length ? await db.select({ id: teams.id, format: teams.format }).from(teams).where(inArray(teams.id, teamIds)) : [];
  const formats = Object.fromEntries(formatRows.map((t) => [t.id, t.format]));

  return { today, now, formats, events, answers, responderNames, jobs, myPlayerIds, guestTeams, tournaments, changes: await changeMarksFor(events) };
}

type Refusal = { error: string; status: 400 | 404 | 409 };
type KidLike = Pick<Kid, "playerId" | "name" | "teamId" | "teamCode" | "teamKind" | "guestUntil">;

/**
 * One kid's answer to one game or practice. Only their own kids, only that
 * kid's team's events, only upcoming ones that aren't cancelled, and a guest
 * only up to their last day. Coaches get a push when someone drops out.
 */
export async function answerRsvp(
  userId: string,
  kids: KidLike[],
  input: { playerId: string | null; eventType: unknown; eventId: string | null; status: unknown }
): Promise<{ ok: true; status: RsvpStatus } | Refusal> {
  const { playerId, eventType, eventId, status } = input;
  const kid = kids.find((k) => k.playerId === playerId);
  if (!kid || !eventId || !isRsvpStatus(status) || (eventType !== "game" && eventType !== "practice")) {
    return { error: "You can't answer for that player.", status: 400 };
  }
  const event = await getTeamEvent(kid.teamId, eventType, eventId);
  if (!event || event.cancelled || event.date < todayISO() || !withinCutoff(event.date, kid.guestUntil)) {
    return { error: "That event is over or cancelled.", status: 400 };
  }

  const previous = await setRsvp({ teamId: kid.teamId, playerId: kid.playerId, eventType, eventId, status, respondedBy: userId });

  if (status === "no" && previous !== "no") {
    await sendPush(await getCoachUserIds(kid.teamId), "dropouts", {
      title: `${kid.name.split(" ")[0]} can't make it`,
      body: `${kid.name} is out for ${eventPhrase(event)} ${eventDayPhrase(event.date)}.`,
      url: teamPath(kid.teamCode, `rsvps/${event.type}/${event.id}`),
      tag: `rsvp-${event.key}`,
    });
  }
  return { ok: true, status };
}

// The event a job is on, if the family can see it and it can still change:
// not cancelled, not past, and (for a guest family) not after the last day
async function changeableEvent(kids: KidLike[], teamId: string, job: { eventType: "game" | "practice"; eventId: string }) {
  const event = await getTeamEvent(teamId, job.eventType, job.eventId);
  const visible = event && clipEvents([event], cutoffsByTeam(kids)).length > 0;
  return event && visible && !event.cancelled && event.date >= todayISO() ? event : null;
}

/**
 * Takes an open spot on a volunteer job for the family. The spot is kept
 * under `playerId` (one of their kids on the job's team), or their first kid
 * there when it's null.
 */
export async function volunteerForJob(
  userId: string,
  kids: KidLike[],
  input: { jobId: string | null; playerId: string | null }
): Promise<{ ok: true; teamId: string } | Refusal> {
  const refused: Refusal = { error: "You can't sign up for that one.", status: 400 };
  let kid = input.playerId ? kids.find((k) => k.playerId === input.playerId) : undefined;
  if (input.playerId && !kid) return refused;
  // Without a kid named, the job's own team decides which kid holds the spot
  if (!kid) {
    for (const teamId of new Set(kids.map((k) => k.teamId))) {
      if (await getJob(teamId, input.jobId)) {
        kid = kids.find((k) => k.teamId === teamId);
        break;
      }
    }
  }
  const job = kid ? await getJob(kid.teamId, input.jobId) : null;
  if (!kid || !job || job.mode !== "volunteer") return refused;
  if (!(await changeableEvent(kids, kid.teamId, job))) return { error: "That event is over or cancelled.", status: 400 };
  const family = (await teamFamilies([kid.teamId])).get(kid.playerId);
  if (!family) return refused;
  const ok = await takeSpot(job, { family, playerId: kid.playerId }, userId, "app");
  const taken = kid.teamKind === "adult" ? "you're already on it" : "your family's already on it";
  return ok ? { ok: true, teamId: kid.teamId } : { error: `Someone just took the last spot, or ${taken}.`, status: 409 };
}

/** Gives back a spot the family holds ("Can't do it"); staff get a push. `jobId`, when given, must be the signup's job. */
export async function giveBackJob(
  userId: string,
  kids: KidLike[],
  input: { signupId: string | null; jobId?: string | null }
): Promise<{ ok: true; teamId: string } | Refusal> {
  const found = await getSignup(input.signupId);
  if (found && input.jobId !== undefined && found.job.id !== input.jobId) return { error: "That isn't yours to give back.", status: 404 };
  const teamKids = found ? kids.filter((k) => k.teamId === found.job.teamId) : [];
  const families = found ? await teamFamilies([found.job.teamId]) : new Map();
  const mine = found?.signup.playerId && teamKids.some((k) => families.get(k.playerId)?.playerIds.includes(found.signup.playerId!));
  if (!found || !mine) return { error: "That isn't yours to give back.", status: 400 };
  const event = await changeableEvent(kids, found.job.teamId, found.job);
  if (!event) return { error: "That event is over or cancelled.", status: 400 };
  await releaseSpot(found.signup.id);
  await alertJobGivenBack(found.job, event, families.get(found.signup.playerId!)?.label ?? (teamKids[0]?.teamKind === "adult" ? "A player" : "A family"), userId);
  return { ok: true, teamId: found.job.teamId };
}

/** One job as the app shows it to this family, after taking or giving back a spot (null if it's gone) */
export async function jobForFamily(userId: string, kids: Kid[], jobId: string): Promise<JobJson | null> {
  const s = await loadFamilySchedule(userId, kids);
  for (const [key, list] of Object.entries(s.jobs)) {
    const job = list.find((j) => j.id === jobId);
    if (!job) continue;
    const event = s.events.find((e) => e.key === key)!;
    const signsUp = kids.some((k) => k.teamId === event.teamId && withinCutoff(event.date, k.guestUntil));
    return jobJson(job, new Set(s.myPlayerIds), !event.cancelled && event.date >= s.today, signsUp);
  }
  return null;
}

import { db, guardians } from "~/db";
import { and, eq } from "drizzle-orm";
import { grantsAccess } from "~/utils/access-filters.server";
import { getEventRsvps, getTeamPlayers, setRsvp } from "~/utils/schedule.server";
import { getUserNames } from "~/utils/family.server";
import { getTeamStaff, teamKindById } from "~/utils/team-access.server";
import { teamWords } from "~/utils/team-words";
import { parseId } from "~/utils/ids";
import { todayISO } from "~/utils/dates";
import { isRsvpStatus, type RsvpStatus, type ScheduleEvent } from "~/utils/schedule";
import { addJob, alertAssigned, askForVolunteers, deleteJob, getJob, getSignup, jobsByEvent, releaseSpot, remindHolders, takeSpot, teamFamilies, updateJob } from "~/utils/jobs.server";
import { readJobForm } from "~/utils/jobs";

// The event page for staff (schedule.event, schedule.jobs): who's coming, and
// the event's jobs. The web's event page (team.rsvps.tsx) and the apps'
// /api/v1/teams/:teamId/events/... routes both call these, so the rules live
// here once. The caller has already checked the person is on the team's staff
// and that the event is the team's.

type FormLike = { get(name: string): unknown };

export async function loadStaffEvent(teamId: string, event: ScheduleEvent) {
  const players = await getTeamPlayers(teamId, { on: event.date });
  const answers = await getEventRsvps(event.type, event.id);
  const names = await getUserNames([...new Set(answers.map((a) => a.respondedBy))]);
  const linked = new Set(
    (await db.select({ playerId: guardians.playerId }).from(guardians).where(and(eq(guardians.teamId, teamId), grantsAccess()))).map((g) => g.playerId)
  );

  const families = await teamFamilies([teamId]);
  // Families on the team that day (a guest's only up to their last day)
  const onTeam = new Set(players.map((p) => p.id));
  const familyOptions = [...new Map([...families.values()].filter((f) => f.playerIds.some((id) => onTeam.has(id))).map((f) => [f.key, f])).values()]
    .sort((a, b) => a.label.localeCompare(b.label))
    .map((f) => ({ value: `player:${f.playerIds[0]}`, label: f.label, playerIds: f.playerIds }));
  const staffOptions = (await getTeamStaff(teamId)).map((m) => ({ value: `staff:${m.userId}`, label: m.name || m.email.split("@")[0], userId: m.userId }));

  return {
    event,
    jobs: (await jobsByEvent([teamId], families))[event.key] ?? [],
    familyOptions,
    staffOptions,
    today: todayISO(),
    players: players.map((p) => {
      const a = answers.find((x) => x.playerId === p.id);
      return {
        ...p,
        status: (a?.status ?? null) as RsvpStatus | null,
        note: a?.note ?? null,
        respondedBy: a ? names.get(a.respondedBy) ?? null : null,
        familyLinked: linked.has(p.id),
      };
    }),
  };
}

export type StaffEventResult = { ok: true } | { message: string } | { error: string; status: number };

export const STAFF_EVENT_INTENTS = new Set(["rsvp", "addJob", "editJob", "deleteJob", "assign", "unassign", "remindJob", "askJob"]);

// Staff answering for a family, and managing the event's jobs. Past events can
// still be corrected, so the season's record stays right; only reminders need
// the event to be ahead.
export async function staffEventAction(intent: string, form: FormLike, userId: string, teamId: string, event: ScheduleEvent): Promise<StaffEventResult> {
  if (intent === "rsvp") {
    const playerId = parseId(form.get("playerId"));
    const status = form.get("status");
    const players = await getTeamPlayers(teamId, { on: event.date });
    if (!playerId || !players.some((p) => p.id === playerId) || !isRsvpStatus(status)) {
      return { error: "Can't RSVP for that player", status: 400 };
    }
    await setRsvp({ teamId, playerId, eventType: event.type, eventId: event.id, status, respondedBy: userId });
    return { ok: true };
  }

  if (intent === "addJob") {
    const parsed = readJobForm(form);
    if ("error" in parsed) return { error: parsed.error, status: 400 };
    await addJob(teamId, event, parsed.values, userId);
    return { ok: true };
  }

  if (intent === "unassign") {
    const found = await getSignup(parseId(form.get("signupId")));
    if (!found || found.job.teamId !== teamId || found.job.eventId !== event.id) return { error: "Already off it.", status: 400 };
    await releaseSpot(found.signup.id);
    return { ok: true };
  }

  if (!STAFF_EVENT_INTENTS.has(intent)) return { error: "Unknown action", status: 400 };

  const job = await getJob(teamId, parseId(form.get("jobId")));
  if (!job || job.eventType !== event.type || job.eventId !== event.id) return { error: "That job is gone.", status: 404 };
  const upcoming = !event.cancelled && event.date >= todayISO();

  if (intent === "editJob") {
    const parsed = readJobForm(form);
    if ("error" in parsed) return { error: parsed.error, status: 400 };
    await updateJob(job, parsed.values);
    return { ok: true };
  }
  if (intent === "deleteJob") {
    await deleteJob(job);
    return { ok: true };
  }

  const families = await teamFamilies([teamId]);
  if (intent === "assign") {
    const [kind, rawId] = String(form.get("who") ?? "").split(":");
    const id = parseId(rawId);
    if (kind === "player" && id && families.has(id)) {
      const family = families.get(id)!;
      if (!(await takeSpot(job, { family, playerId: id }, userId, "coach"))) return { error: "It's full, or they're already on it.", status: 409 };
      if (upcoming) await alertAssigned(job, event, family);
      return { ok: true };
    }
    if (kind === "staff" && id && (await getTeamStaff(teamId)).some((m) => m.userId === id)) {
      if (!(await takeSpot(job, { userId: id }, userId, "coach"))) return { error: "It's full, or they're already on it.", status: 409 };
      return { ok: true };
    }
    return { error: "Pick a family or someone on staff.", status: 400 };
  }

  if (!upcoming) return { error: "This event is over or cancelled.", status: 400 };
  if (intent === "remindJob") {
    const reached = await remindHolders(job, event, families);
    return { message: reached === 0 ? "No one to remind: nobody on it has joined the app yet." : `Reminded ${reached} ${reached === 1 ? "person" : "people"}.` };
  }
  const asked = await askForVolunteers(job, event, families);
  const w = teamWords(await teamKindById(teamId));
  const asker = w.kind === "adult" ? ["player", "players"] : ["parent", "parents"];
  return { message: asked === 0 ? `No one to ask: no other ${w.families} have joined the app yet.` : `Asked ${asked} ${asked === 1 ? asker[0] : asker[1]}.` };
}

import { and, eq, gte, sql } from "drizzle-orm";
import { db, games, practices, type Team } from "~/db";
import { arrivePhrase, resolveArrive } from "~/utils/arrival";
import { formatGameDateTime, todayISO } from "~/utils/dates";
import { recordChanges, snapshotOf } from "~/utils/event-changes.server";
import { changeSentence } from "~/utils/event-changes";
import { getParentUserIds } from "~/utils/family.server";
import { gameNotesText, parseGameNotes, serializeGameNotes } from "~/utils/game-notes";
import { usersWithPush } from "~/utils/messages.server";
import { deletePractices, describeSeries } from "~/utils/practices.server";
import { describePractice } from "~/utils/schedule";
import { getEvents, getTeamEvent, noticeFor, notifyFamilies, postScheduleNotice } from "~/utils/schedule.server";
import {
  gameFormJson,
  practiceFormJson,
  readGameForm,
  readPracticeDates,
  readPracticeDetails,
  readStatusNotice,
  type FormLike,
  type Reach,
} from "~/utils/schedule-forms";
import { teamWords, teamKindOf } from "~/utils/team-words";
import { checkGameTournament, getTournament, tournamentChoices } from "~/utils/tournaments.server";

// Adding and editing games and practices (schedule.staff), for the web's forms
// and the apps' API alike, so both follow the same rules: who hears about a
// change, what's posted in the team chat, what a series edit reaches. The
// caller has checked the person is on the team's staff. Form rules and the
// apps' JSON: utils/schedule-forms.ts.

type Sender = { id: string; name: string | null; email: string };
type Result = { error: string } | { ok: true };

export type GameRecord = typeof games.$inferSelect;
export type PracticeRecord = typeof practices.$inferSelect;

export async function findGame(teamId: string, gameId: string | null) {
  if (!gameId) return null;
  const [game] = await db.select().from(games).where(and(eq(games.id, gameId), eq(games.teamId, teamId))).limit(1);
  return game ?? null;
}

export async function findPractice(teamId: string, practiceId: string | null) {
  if (!practiceId) return null;
  const [practice] = await db.select().from(practices).where(and(eq(practices.id, practiceId), eq(practices.teamId, teamId))).limit(1);
  return practice ?? null;
}

/** Who a change notification would reach: parents on the app, and those with notifications on */
export async function notifyReach(teamId: string): Promise<Reach> {
  const parents = await getParentUserIds(teamId);
  return { parents: parents.length, withPush: (await usersWithPush(parents)).size };
}

// Games

/** The new-game form, starting in a tournament (and on its first day) when one is picked */
export async function newGameForm(team: Team, tournamentId: string | null) {
  const picked = await getTournament(team.id, tournamentId);
  return gameFormJson({
    kind: teamKindOf(team.kind),
    game: null,
    coachNotes: "",
    gameArriveDefault: team.gameArriveMinutes,
    tournaments: await tournamentChoices(team.id, todayISO()),
    picked: picked ? { id: picked.id, startDate: picked.startDate } : null,
  });
}

export async function editGameForm(team: Team, game: GameRecord) {
  return gameFormJson({
    kind: teamKindOf(team.kind),
    game,
    coachNotes: gameNotesText(game.notes),
    gameArriveDefault: team.gameArriveMinutes,
    tournaments: await tournamentChoices(team.id, todayISO(), game.tournamentId),
    reach: await notifyReach(team.id),
  });
}

/** Adds a game and tells families on the app (on the day's guests too, if it's within theirs) */
export async function createGame(team: Team, form: FormLike): Promise<{ error: string } | { game: GameRecord }> {
  const parsed = readGameForm(form);
  if ("error" in parsed) return parsed;
  const inTournament = await checkGameTournament(team.id, form.get("tournamentId") as FormDataEntryValue | null, parsed.values.gameDate);
  if ("error" in inTournament) return inTournament;

  const [game] = await db
    .insert(games)
    .values({ teamId: team.id, ...parsed.values, tournamentId: inTournament.tournamentId, notes: serializeGameNotes({ text: parsed.notesText }) })
    .returning();

  await notifyFamilies(
    team.id,
    {
      title: `Game added: vs ${game.opponent}`,
      body: `${formatGameDateTime(game.gameDate, game.gameTime)}${game.field ? ` at ${game.field}` : ""}.${arrivePhrase(game.gameTime, resolveArrive(game.arriveMinutes, team.gameArriveMinutes))} Tap to RSVP.`,
      tag: `game-${game.id}`,
    },
    [game.gameDate]
  );
  return { game };
}

/**
 * Saves a game's details, keeping the lineup planner's formations in its
 * notes. Families hear about it only when `notifyFamilies` is ticked, and
 * never about a cancelled game.
 */
export async function updateGame(team: Team, sender: Sender, game: GameRecord, form: FormLike): Promise<Result> {
  const parsed = readGameForm(form);
  if ("error" in parsed) return parsed;
  const inTournament = await checkGameTournament(team.id, form.get("tournamentId") as FormDataEntryValue | null, parsed.values.gameDate);
  if ("error" in inTournament) return inTournament;

  const before = await getTeamEvent(team.id, "game", game.id);
  await db
    .update(games)
    .set({
      ...parsed.values,
      tournamentId: inTournament.tournamentId,
      notes: serializeGameNotes({ ...parseGameNotes(game.notes), text: parsed.notesText }),
      updatedAt: sql`CURRENT_TIMESTAMP`,
    })
    .where(eq(games.id, game.id));

  const after = await getTeamEvent(team.id, "game", game.id);
  if (form.get("notifyFamilies") === "1" && before && after && !after.cancelled) {
    const was = snapshotOf(before);
    const now = snapshotOf(after);
    const sentence = changeSentence(was, now, "game");
    if (sentence) await recordChanges(team.id, "game", [{ eventId: game.id, before: was }], sender.id);
    const title = `${sentence ? "Game changed" : "Game updated"}: vs ${parsed.values.opponent}`;
    const summary = `${formatGameDateTime(after.date, after.time)}${after.location ? ` at ${after.location}` : ""}.`;
    await notifyFamilies(team.id, { title, body: sentence ?? `${summary} Tap for the details.`, tag: `game-${game.id}` }, [parsed.values.gameDate]);
    await postScheduleNotice(team.id, sender, sentence ?? summary, noticeFor("changed", after, { before: was }));
  }
  return { ok: true };
}

// Practices

// This practice and the later ones in its series
function laterInSeries(practice: PracticeRecord) {
  return and(eq(practices.teamId, practice.teamId), eq(practices.seriesId, practice.seriesId!), gte(practices.practiceDate, practice.practiceDate));
}

/** This practice and the later ones in its series (1 when it isn't in one) */
export async function seriesFrom(practice: PracticeRecord) {
  if (!practice.seriesId) return [practice.id];
  return (await db.select({ id: practices.id }).from(practices).where(laterInSeries(practice))).map((p) => p.id);
}

export function newPracticeForm(team: Team) {
  return practiceFormJson({ kind: teamKindOf(team.kind), practice: null, today: todayISO(), practiceArriveDefault: team.practiceArriveMinutes });
}

export async function editPracticeForm(team: Team, practice: PracticeRecord) {
  return practiceFormJson({
    kind: teamKindOf(team.kind),
    practice,
    today: todayISO(),
    practiceArriveDefault: team.practiceArriveMinutes,
    following: practice.seriesId ? (await seriesFrom(practice)).length : 0,
    summary: describePractice(practice),
    reach: await notifyReach(team.id),
  });
}

/** One practice, or a weekly series, and a push to families on the app */
export async function createPractices(team: Team, sender: Sender, form: FormLike): Promise<{ error: string } | { ids: string[] }> {
  const details = readPracticeDetails(form);
  if ("error" in details) return details;
  const days = readPracticeDates(form);
  if ("error" in days) return days;

  const seriesId = days.repeat ? crypto.randomUUID() : null;
  const rows = await db
    .insert(practices)
    .values(days.dates.map((practiceDate) => ({ teamId: team.id, seriesId, practiceDate, ...details.values, createdBy: sender.id })))
    .returning({ id: practices.id });

  const v = details.values;
  const arrive = arrivePhrase(v.startTime, resolveArrive(v.arriveMinutes, team.practiceArriveMinutes));
  await notifyFamilies(
    team.id,
    days.repeat
      ? { title: "Practice schedule posted", body: `${describeSeries(days.weekdays, days.dates, v.startTime, v.endTime)}.${arrive} Tap to RSVP.`, tag: `practices-${seriesId}` }
      : { title: "Practice added", body: `${describePractice({ practiceDate: days.dates[0], ...v })}.${arrive} Tap to RSVP.` },
    days.dates
  );
  return { ids: rows.map((r) => r.id) };
}

/**
 * Saves a practice: `practiceDate` moves only this one; with `applyToSeries`
 * ticked, time, arrival, place and notes go to the later ones in its series
 * too. Families hear about it only when `notifyFamilies` is ticked and the
 * practice isn't cancelled; a whole series goes to regular families only.
 */
export async function updatePractice(team: Team, sender: Sender, practice: PracticeRecord, form: FormLike): Promise<Result> {
  const details = readPracticeDetails(form);
  if ("error" in details) return details;
  const practiceDate = String(form.get("practiceDate") ?? "").trim();
  if (!/^\d{4}-\d{2}-\d{2}$/.test(practiceDate)) return { error: "Pick a date" };

  const applyToSeries = Boolean(practice.seriesId) && (form.get("applyToSeries") === "on" || form.get("applyToSeries") === "1");
  const affected = applyToSeries ? await seriesFrom(practice) : [practice.id];
  const snapshots = async () =>
    new Map(
      (await getEvents([team.id], { from: practice.practiceDate < practiceDate ? practice.practiceDate : practiceDate }))
        .filter((e) => e.type === "practice" && affected.includes(e.id))
        .map((e) => [e.id, e])
    );
  const beforeEvents = await snapshots();

  if (applyToSeries) {
    // Time, place and notes for the rest of the series; the date only moves this one
    await db.update(practices).set({ ...details.values, updatedAt: sql`CURRENT_TIMESTAMP` }).where(laterInSeries(practice));
  }
  await db.update(practices).set({ practiceDate, ...details.values, updatedAt: sql`CURRENT_TIMESTAMP` }).where(eq(practices.id, practice.id));

  if (form.get("notifyFamilies") === "1" && practice.status === "scheduled") {
    const afterEvents = await snapshots();
    const changed: { eventId: string; before: ReturnType<typeof snapshotOf> }[] = [];
    for (const [id, was] of beforeEvents) {
      const now = afterEvents.get(id);
      if (!now || now.cancelled) continue;
      if (changeSentence(snapshotOf(was), snapshotOf(now), "practice")) changed.push({ eventId: id, before: snapshotOf(was) });
    }
    await recordChanges(team.id, "practice", changed, sender.id);
    const was = beforeEvents.get(practice.id);
    const now = afterEvents.get(practice.id);
    const sentence = was && now ? changeSentence(snapshotOf(was), snapshotOf(now), "practice", { andLater: applyToSeries }) : null;
    const title = sentence ? (applyToSeries ? "Practice schedule changed" : "Practice changed") : "Practice updated";
    const summary = `${describePractice({ practiceDate, ...details.values })}.`;
    await notifyFamilies(
      team.id,
      { title, body: sentence ?? `${summary} Tap for the details.`, tag: `practice-${practice.id}` },
      // A whole series runs on past any guest's last day, so only regular families hear about it
      applyToSeries ? [] : [practiceDate]
    );
    await postScheduleNotice(
      team.id,
      sender,
      sentence ?? summary,
      noticeFor("changed", now, { before: was ? snapshotOf(was) : null, laterInSeries: applyToSeries ? affected.length - 1 : 0 })
    );
  }
  return { ok: true };
}

/**
 * Cancels or restores a practice. Families are told only when staff chose to
 * (`notify`), with the title and message they saw and could edit: a push and
 * the message in the team chat with the event card.
 */
export async function setPracticeStatus(team: Team, sender: Sender, practice: PracticeRecord, to: "cancelled" | "scheduled", form: FormLike): Promise<Result> {
  const notice = readStatusNotice(form, teamWords(team.kind).families);
  if ("error" in notice) return notice;
  await db.update(practices).set({ status: to, updatedAt: sql`CURRENT_TIMESTAMP` }).where(eq(practices.id, practice.id));
  if (notice.notify) {
    await notifyFamilies(team.id, { title: notice.title, body: notice.body, tag: `practice-${practice.id}` }, [practice.practiceDate]);
    const event = await getTeamEvent(team.id, "practice", practice.id);
    await postScheduleNotice(team.id, sender, notice.body, noticeFor(to === "cancelled" ? "cancelled" : "restored", event));
  }
  return { ok: true };
}

/** Deletes a practice, or it and the later ones in its series, quietly, with their RSVPs and jobs */
export async function removePractices(team: Team, practice: PracticeRecord, wholeSeries: boolean) {
  const ids = wholeSeries && practice.seriesId ? await seriesFrom(practice) : [practice.id];
  await deletePractices(team.id, ids);
  return ids.length;
}

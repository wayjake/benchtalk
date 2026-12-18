import { z } from "zod";
import { apiError, readBody, requireApiStaff, requireApiUser, type ApiContext } from "~/utils/api.server";
import { parseId } from "~/utils/ids";
import { arriveField, jsonForm } from "~/utils/schedule-forms";
import { findGame, findPractice } from "~/utils/schedule-edit.server";
import { getTournament } from "~/utils/tournaments.server";

// What the apps' schedule.staff routes share (/api/v1/teams/:teamId/games,
// /practices, /tournaments): the staff gate, the thing being edited (404
// unless it's this team's), and the app's JSON turned into the web form's
// fields, so schedule-edit.server.ts reads both the same way.

export async function requireScheduleStaff({ request, params, client }: ApiContext) {
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  return { user, team };
}

export async function requireGame(ctx: ApiContext) {
  const { user, team } = await requireScheduleStaff(ctx);
  const game = await findGame(team.id, parseId(ctx.params.gameId));
  if (!game) throw apiError(404, "not_found", "That game isn't on this team's schedule.");
  return { user, team, game };
}

export async function requirePractice(ctx: ApiContext) {
  const { user, team } = await requireScheduleStaff(ctx);
  const practice = await findPractice(team.id, parseId(ctx.params.practiceId));
  if (!practice) throw apiError(404, "not_found", "That practice isn't on this team's schedule.");
  return { user, team, practice };
}

export async function requireTournament(ctx: ApiContext) {
  const { user, team } = await requireScheduleStaff(ctx);
  const tournament = await getTournament(team.id, parseId(ctx.params.tournamentId));
  if (!tournament) throw apiError(404, "not_found", "That tournament isn't on this team's schedule.");
  return { user, team, tournament };
}

const text = (max: number) => z.string().max(max).nullish();
/** How early to arrive: null or missing follows the team default, 0 = none, else minutes */
const arrive = z.number().int().min(0).max(180).nullish();

const GameBody = z.object({
  opponent: z.string().max(200),
  date: z.string().max(20),
  time: text(10),
  homeAway: z.string().max(10).nullish(),
  field: text(500),
  familyNotes: text(5000),
  coachNotes: text(10000),
  arriveMinutes: arrive,
  tournamentId: text(80),
  /** Editing only: tell families (a push and a notice in the team chat) */
  notifyFamilies: z.boolean().nullish(),
});

/** A game as the app sends it, as the web's game form */
export async function readGameBody(request: Request) {
  const b = await readBody(request, GameBody);
  return jsonForm({
    opponent: b.opponent,
    gameDate: b.date,
    gameTime: b.time,
    homeAway: b.homeAway,
    field: b.field,
    familyNotes: b.familyNotes,
    notes: b.coachNotes,
    arriveMinutes: arriveField(b.arriveMinutes),
    tournamentId: b.tournamentId,
    notifyFamilies: b.notifyFamilies,
  });
}

const PracticeDetails = {
  startTime: text(10),
  endTime: text(10),
  location: text(1000),
  notes: text(5000),
  arriveMinutes: arrive,
};

const NewPracticeBody = z.object({
  repeat: z.enum(["once", "weekly"]),
  startDate: z.string().max(20),
  endDate: text(20),
  weekdays: z.array(z.number().int()).max(7).nullish(),
  ...PracticeDetails,
});

/** New practices as the app sends them, as the web's Add practice form */
export async function readNewPracticeBody(request: Request) {
  const b = await readBody(request, NewPracticeBody);
  return jsonForm({ ...b, weekday: b.weekdays ?? [], arriveMinutes: arriveField(b.arriveMinutes) });
}

const PracticeBody = z.object({
  date: z.string().max(20),
  ...PracticeDetails,
  /** Time, arrival, place and notes for the later practices in its series too */
  applyToSeries: z.boolean().nullish(),
  notifyFamilies: z.boolean().nullish(),
});

export async function readPracticeBody(request: Request) {
  const b = await readBody(request, PracticeBody);
  return jsonForm({ ...b, practiceDate: b.date, arriveMinutes: arriveField(b.arriveMinutes) });
}

const StatusBody = z.object({
  status: z.enum(["cancelled", "scheduled"]),
  notify: z.boolean(),
  title: text(500),
  body: text(2000),
});

export async function readStatusBody(request: Request) {
  const b = await readBody(request, StatusBody);
  return { to: b.status, form: jsonForm({ notify: b.notify, title: b.title, body: b.body }) };
}

const TournamentBody = z.object({
  name: z.string().max(500),
  startDate: z.string().max(20),
  endDate: text(20),
  location: text(1000),
  notes: text(5000),
});

export async function readTournamentBody(request: Request) {
  return jsonForm(await readBody(request, TournamentBody));
}

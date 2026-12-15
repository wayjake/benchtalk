import { withinCutoff } from "~/utils/guests";
import { db, games, practices, players, rsvps, type Team } from "~/db";
import { eq, and, gte, asc } from "drizzle-orm";
import { todayISO } from "~/utils/dates";
import { countRsvps, type RsvpCounts } from "~/utils/schedule";
import { expensesByGame } from "~/utils/billing.server";
import { jobsByEvent } from "~/utils/jobs.server";
import { getTournaments } from "~/utils/tournaments.server";
import { arriveTime, resolveArrive } from "~/utils/arrival";

// The staff Schedule (team.games.tsx and GET /api/v1/teams/:teamId/schedule):
// every game (past ones too), upcoming practices, who's coming to each, their
// jobs and expenses, and tournaments. The caller has checked the person is on
// the team's staff.
export async function getTeamSchedule(team: Pick<Team, "id" | "gameArriveMinutes" | "practiceArriveMinutes">) {
  const teamId = team.id;

  // Get all games for this team
  const teamGames = await db
    .select({
      id: games.id,
      opponent: games.opponent,
      gameDate: games.gameDate,
      gameTime: games.gameTime,
      field: games.field,
      homeAway: games.homeAway,
      notes: games.notes,
      familyNotes: games.familyNotes,
      arriveMinutes: games.arriveMinutes,
      tournamentId: games.tournamentId,
      status: games.status,
    })
    .from(games)
    .where(eq(games.teamId, teamId))
    .orderBy(games.gameDate);
  
  // Only upcoming practices: past ones are noise on this page
  const today = todayISO();
  const teamPractices = await db
    .select()
    .from(practices)
    .where(and(eq(practices.teamId, teamId), gte(practices.practiceDate, today)))
    .orderBy(asc(practices.practiceDate), asc(practices.startTime));

  // Who's coming, per event
  const roster = await db.select({ id: players.id, guestUntil: players.guestUntil }).from(players).where(eq(players.teamId, teamId));
  // Guests count only for events up to their last day
  const onTeam = (date: string) => roster.filter((p) => withinCutoff(date, p.guestUntil)).map((p) => p.id);
  const dates = new Map<string, string>([...teamGames.map((g) => [`game-${g.id}`, g.gameDate] as const), ...teamPractices.map((p) => [`practice-${p.id}`, p.practiceDate] as const)]);
  const answers = await db
    .select({ playerId: rsvps.playerId, eventType: rsvps.eventType, eventId: rsvps.eventId, status: rsvps.status })
    .from(rsvps)
    .where(eq(rsvps.teamId, teamId));
  const counts: Record<string, RsvpCounts> = {};
  const keys = [...teamGames.map((g) => `game-${g.id}`), ...teamPractices.map((p) => `practice-${p.id}`)];
  for (const key of keys) {
    counts[key] = countRsvps(onTeam(dates.get(key)!), answers.filter((a) => `${a.eventType}-${a.eventId}` === key));
  }

  return {
    games: teamGames.map((g) => ({ ...g, arriveBy: arriveTime(g.gameTime, resolveArrive(g.arriveMinutes, team.gameArriveMinutes)) })),
    practices: teamPractices.map((p) => ({ ...p, arriveBy: arriveTime(p.startTime, resolveArrive(p.arriveMinutes, team.practiceArriveMinutes)) })),
    counts,
    today,
    expenses: await expensesByGame(teamId),
    jobs: await jobsByEvent([teamId]),
    tournaments: (await getTournaments([teamId])).map((t) => ({ id: t.id, name: t.name, startDate: t.startDate, endDate: t.endDate, location: t.location })),
  };
}

export type TeamSchedule = Awaited<ReturnType<typeof getTeamSchedule>>;
export type { RsvpCounts };

import { and, count, eq, gte } from "drizzle-orm";
import { db, games, players, assignments, teams } from "~/db";
import { addDays, nowInZone } from "~/utils/dates";
import { isOver } from "~/utils/event-end";
import { currentPlayer } from "~/utils/guests.server";
import { withinCutoff } from "~/utils/guests";
import { getEvents, getRsvps } from "~/utils/schedule.server";
import { countRsvps } from "~/utils/schedule";
import { listCoachConversations } from "~/utils/messages.server";
import { countUnmatched } from "~/utils/inbound-email.server";
import { listFamilies } from "~/utils/parent-invites.server";
import { householdsOnApp } from "~/utils/households";
import { getAnnouncementTracker, listAnnouncements } from "~/utils/announcements.server";
import type { OverviewTodo } from "~/utils/team-overview";

// A team's Home for staff (schedule.overview): the next game, the next two
// weeks, the roster and what's waiting on this staff member. The web's
// overview page and GET /api/v1/teams/:teamId/home both read it. Check team
// access before calling.

type Viewer = Parameters<typeof countUnmatched>[0];

export async function getTeamOverview(teamId: string, user: Viewer) {
  // Next few games; the first one gets the spotlight. A game today stays next
  // until it's over, then the one after takes its place (event-end.ts)
  const now = nowInZone();
  const today = now.date;
  const [team] = await db.select({ format: teams.format }).from(teams).where(eq(teams.id, teamId));
  const format = team?.format ?? null;
  const gamesFromToday = await db
    .select({
      id: games.id,
      opponent: games.opponent,
      gameDate: games.gameDate,
      gameTime: games.gameTime,
      field: games.field,
      homeAway: games.homeAway,
    })
    .from(games)
    .where(and(eq(games.teamId, teamId), gte(games.gameDate, today)))
    .orderBy(games.gameDate, games.gameTime)
    .limit(10);
  const upcomingGames = gamesFromToday
    .filter((g) => !isOver({ type: "game", date: g.gameDate, time: g.gameTime, endTime: null }, format, now))
    .slice(0, 5);

  // Which quarters of the next game already have players on the field
  const nextGame = upcomingGames[0];
  let plannedQuarters: number[] = [];
  if (nextGame) {
    const rows = await db
      .selectDistinct({ quarter: assignments.quarter })
      .from(assignments)
      .where(and(eq(assignments.gameId, nextGame.id), eq(assignments.isSittingOut, false)));
    plannedQuarters = rows.map((r) => r.quarter).filter((q): q is number => q !== null);
  }

  const roster = await db
    .select({
      id: players.id,
      name: players.name,
      jerseyNumber: players.jerseyNumber,
      profilePicture: players.profilePicture,
      guestUntil: players.guestUntil,
    })
    .from(players)
    .where(and(eq(players.teamId, teamId), currentPlayer()))
    .orderBy(players.name);

  const [gameCount] = await db
    .select({ count: count() })
    .from(games)
    .where(eq(games.teamId, teamId));

  // The next two weeks of games and practices, with how many have answered
  const [events, answers] = await Promise.all([
    getEvents([teamId], { from: today, to: addDays(today, 13) }),
    getRsvps([teamId]),
  ]);
  const schedule = events
    .filter((e) => !e.cancelled && !isOver(e, format, now))
    .slice(0, 6)
    .map((e) => ({
      key: e.key,
      type: e.type,
      id: e.id,
      title: e.title,
      date: e.date,
      time: e.time,
      endTime: e.endTime,
      location: e.location,
      arriveBy: e.arriveBy,
      // Guests count only for events up to their last day
      counts: countRsvps(roster.filter((p) => withinCutoff(e.date, p.guestUntil)).map((p) => p.id), answers.filter((a) => a.eventType === e.type && a.eventId === e.id)),
    }));

  // What's waiting on the coach
  const [conversations, unmatched, families, announcements] = await Promise.all([
    listCoachConversations(teamId, user.id),
    countUnmatched(user, teamId),
    listFamilies(null, teamId),
    listAnnouncements(teamId),
  ]);
  // Unread family threads and group chats (the team chat and channels are left out: everyone talks there)
  const unreadThreads = conversations
    .filter((c) => c.unread > 0 && (c.kind === "direct" || c.kind === "group"))
    .map((c) => ({ id: c.id, title: c.title, subtitle: c.subtitle, preview: c.lastMessagePreview, at: c.lastMessageAt }));

  // Announcements from the last two weeks that asked for something and
  // haven't heard back from everyone, counted the way the tracker does
  const recentAsks = announcements.filter(
    (a) => a.ask !== "none" && a.createdAt.slice(0, 10) >= addDays(today, -14)
  );
  const waiting = (
    await Promise.all(
      recentAsks.map(async (a) => {
        const tracker = await getAnnouncementTracker(a.id, teamId, user.id);
        return tracker && tracker.stats.awaiting > 0
          ? { id: a.id, subject: a.subject, ask: a.ask, awaiting: tracker.stats.awaiting, total: tracker.stats.total }
          : null;
      })
    )
  ).filter((a) => a !== null);

  const withEmail = new Set(families.flatMap((f) => f.kids.map((k) => k.id)));
  const { households, notOnApp } = householdsOnApp(families);
  const todo = {
    unreadThreads,
    waiting,
    unmatched,
    notJoined: notOnApp.length,
    familyCount: households.length,
    missingEmail: roster.filter((p) => !withEmail.has(p.id)).length,
  };

  // When to arrive for the next game, from its event (looked up on its own when it's past the two weeks)
  const nextEvent = nextGame
    ? (events.find((e) => e.key === `game-${nextGame.id}`) ??
      (await getEvents([teamId], { from: nextGame.gameDate, to: nextGame.gameDate })).find((e) => e.key === `game-${nextGame.id}`))
    : undefined;
  const nextArriveBy = nextEvent?.arriveBy ?? null;

  return { today, upcomingGames, nextArriveBy, plannedQuarters, roster, totalGames: gameCount?.count || 0, schedule, todo: todo satisfies OverviewTodo };
}

import { and, eq, inArray, sql } from "drizzle-orm";
import { assignments, db, games, players, shareLinks, sitOuts } from "~/db";
import { absoluteUrl } from "~/utils/feed-json";
import { parseGameNotes, serializeGameNotes } from "~/utils/game-notes";
import { onTeamOn } from "~/utils/guests.server";
import { getImageUrl } from "~/utils/image";
import {
  buildQuarters,
  lineupJson,
  positionOnFormation,
  type LineupEdit,
  type LineupFormat,
  type OutReason,
} from "~/utils/lineup-json";
import { teamPath } from "~/utils/team-path";

// The lineup planner's writes, shared by the web planner
// (team.games.game.lineup.tsx) and the apps' /api/v1/teams/:teamId/games/:gameId/lineup.
// Callers check the team, the game and the player before calling.

type Game = typeof games.$inferSelect;
type Team = { id: string; code: string; format: string };

export const lineupFormat = (format: string): LineupFormat => (format === "11v11" || format === "9v9" || format === "7v7" ? format : "9v9");

export async function assignPlayer(gameId: string, playerId: string, positionNumber: number, positionName: string | null, quarter: number) {
  // The player leaves wherever they were this quarter, and whoever held the position leaves it
  await db.delete(assignments).where(and(eq(assignments.gameId, gameId), eq(assignments.playerId, playerId), eq(assignments.quarter, quarter)));
  await db
    .delete(assignments)
    .where(and(eq(assignments.gameId, gameId), eq(assignments.positionNumber, positionNumber), eq(assignments.quarter, quarter), eq(assignments.isSittingOut, false)));
  await db.insert(assignments).values({ gameId, playerId, positionNumber, positionName, quarter, isSittingOut: false });
}

export async function sitOutPlayer(gameId: string, playerId: string, quarter: number) {
  await db.delete(assignments).where(and(eq(assignments.gameId, gameId), eq(assignments.playerId, playerId), eq(assignments.quarter, quarter)));
  await db.insert(assignments).values({ gameId, playerId, positionNumber: 0, positionName: "SUB", quarter, isSittingOut: true });
}

/** Empties a field position, or with position 0 takes a player (or, without one, everyone) off the bench */
export async function clearPosition(gameId: string, positionNumber: number, quarter: number, playerId: string | null) {
  if (positionNumber === 0) {
    await db
      .delete(assignments)
      .where(
        and(
          eq(assignments.gameId, gameId),
          eq(assignments.positionNumber, 0),
          eq(assignments.quarter, quarter),
          eq(assignments.isSittingOut, true),
          playerId ? eq(assignments.playerId, playerId) : undefined,
        ),
      );
    return;
  }
  await db
    .delete(assignments)
    .where(and(eq(assignments.gameId, gameId), eq(assignments.positionNumber, positionNumber), eq(assignments.quarter, quarter), eq(assignments.isSittingOut, false)));
}

/** Takes a player off the field and the bench this quarter, back to still to place */
export async function unplacePlayer(gameId: string, playerId: string, quarter: number) {
  await db.delete(assignments).where(and(eq(assignments.gameId, gameId), eq(assignments.playerId, playerId), eq(assignments.quarter, quarter)));
}

export async function saveFormation(gameId: string, quarter: number, formationIndex: number) {
  const [current] = await db.select({ notes: games.notes }).from(games).where(eq(games.id, gameId)).limit(1);
  if (!current) return false;
  const notes = parseGameNotes(current.notes);
  const quarterFormations = { ...(notes.quarterFormations || {}), [quarter]: formationIndex };
  await db
    .update(games)
    .set({ notes: serializeGameNotes({ ...notes, quarterFormations }), updatedAt: sql`CURRENT_TIMESTAMP` })
    .where(eq(games.id, gameId));
  return true;
}

/** Absent or injured for these quarters: off the field and the bench there */
export async function markOut(gameId: string, playerId: string, quarters: number[], reason: OutReason) {
  for (const quarter of quarters) {
    await db.delete(assignments).where(and(eq(assignments.gameId, gameId), eq(assignments.playerId, playerId), eq(assignments.quarter, quarter)));
    await db.delete(sitOuts).where(and(eq(sitOuts.gameId, gameId), eq(sitOuts.playerId, playerId), eq(sitOuts.quarter, quarter)));
    await db.insert(sitOuts).values({ gameId, playerId, quarter, reason });
  }
}

export async function clearOut(gameId: string, playerId: string, quarter: number) {
  await db.delete(sitOuts).where(and(eq(sitOuts.gameId, gameId), eq(sitOuts.playerId, playerId), eq(sitOuts.quarter, quarter)));
}

/** Every field and bench spot in every quarter; absences and formations stay */
export async function clearLineup(gameId: string) {
  await db.delete(assignments).where(eq(assignments.gameId, gameId));
}

/** A fresh 24-hour public link, replacing any other for this game */
export async function createShareLink(gameId: string, teamId: string, userId: string, origin: string) {
  const shareId = Math.random().toString(36).substring(2) + Date.now().toString(36);
  const expiresAt = new Date(Date.now() + 24 * 60 * 60 * 1000).toISOString();
  await db.delete(shareLinks).where(eq(shareLinks.gameId, gameId));
  await db.insert(shareLinks).values({ gameId, teamId, shareId, expiresAt, createdBy: userId });
  return { shareId, shareUrl: `${origin}/public/game/${shareId}` };
}

async function activeShareId(gameId: string) {
  const [link] = await db
    .select({ shareId: shareLinks.shareId })
    .from(shareLinks)
    .where(and(eq(shareLinks.gameId, gameId), sql`datetime(${shareLinks.expiresAt}) > datetime('now')`))
    .limit(1);
  return link?.shareId ?? null;
}

/** The players on the team on the game's day (a guest only up to their last day), and the game's saved rows */
async function lineupRows(teamId: string, game: Game) {
  const [roster, saved, absences] = await Promise.all([
    db
      .select({
        id: players.id,
        name: players.name,
        jerseyNumber: players.jerseyNumber,
        profilePicture: players.profilePicture,
        preferredPositions: players.preferredPositions,
      })
      .from(players)
      .where(and(eq(players.teamId, teamId), onTeamOn(game.gameDate)))
      .orderBy(players.name),
    db
      .select({
        playerId: assignments.playerId,
        positionNumber: assignments.positionNumber,
        quarter: assignments.quarter,
        isSittingOut: assignments.isSittingOut,
      })
      .from(assignments)
      .where(eq(assignments.gameId, game.id)),
    db
      .select({ playerId: sitOuts.playerId, quarter: sitOuts.quarter, reason: sitOuts.reason })
      .from(sitOuts)
      .where(and(eq(sitOuts.gameId, game.id), inArray(sitOuts.reason, ["absent", "injured"]))),
  ]);
  return { roster, saved, absences };
}

/** The planner as the apps get it (GET .../lineup and every edit's answer) */
export async function lineupPage(team: Team, game: Game, origin: string) {
  const { roster, saved, absences } = await lineupRows(team.id, game);
  const shareId = await activeShareId(game.id);
  return lineupJson({
    format: lineupFormat(team.format),
    game,
    players: roster.map((p) => {
      const path = getImageUrl(p.profilePicture);
      return { ...p, photoUrl: path ? absoluteUrl(path, origin) : null };
    }),
    assignments: saved,
    absences,
    savedFormations: parseGameNotes(game.notes).quarterFormations || {},
    shareUrl: shareId ? `${origin}/public/game/${shareId}` : null,
    webPath: teamPath(team, `games/${game.id}/lineup`),
  });
}

/**
 * One edit from the app. Assigning a player who already has a position this
 * quarter to a filled position swaps the two, as dragging does on the web;
 * from the bench or still to place, whoever held it goes back to still to
 * place. Assigning or benching a player who was out brings them back.
 */
export async function applyLineupEdit(team: Team, game: Game, userId: string, edit: LineupEdit, origin: string) {
  const format = lineupFormat(team.format);
  const savedFormations = parseGameNotes(game.notes).quarterFormations || {};
  const { roster, saved, absences } = await lineupRows(team.id, game);
  const ids = new Set(roster.map((p) => p.id));
  if ("playerId" in edit && !ids.has(edit.playerId)) return { error: "That player isn't on the team for this game.", status: 404 as const };

  switch (edit.action) {
    case "assign": {
      const position = positionOnFormation(format, savedFormations, edit.quarter, edit.position);
      if (!position) return { error: "That position isn't on this quarter's formation.", status: 400 as const };
      const quarter = buildQuarters(format, ids, saved, absences, savedFormations)[edit.quarter - 1];
      const from = [...quarter.field].find(([, id]) => id === edit.playerId)?.[0] ?? null;
      const holder = quarter.field.get(edit.position) ?? null;
      if (from === edit.position) return {};
      if (quarter.out.has(edit.playerId)) await clearOut(game.id, edit.playerId, edit.quarter);
      await assignPlayer(game.id, edit.playerId, edit.position, position.abbreviation, edit.quarter);
      if (holder && from !== null) {
        const back = positionOnFormation(format, savedFormations, edit.quarter, from);
        await assignPlayer(game.id, holder, from, back?.abbreviation ?? null, edit.quarter);
      }
      return {};
    }
    case "bench":
      await clearOut(game.id, edit.playerId, edit.quarter);
      await sitOutPlayer(game.id, edit.playerId, edit.quarter);
      return {};
    case "unplace":
      await unplacePlayer(game.id, edit.playerId, edit.quarter);
      return {};
    case "out":
      await markOut(game.id, edit.playerId, edit.quarters, edit.reason);
      return {};
    case "back":
      await clearOut(game.id, edit.playerId, edit.quarter);
      return {};
    case "formation":
      await saveFormation(game.id, edit.quarter, edit.formation);
      return {};
    case "copy": {
      // The other quarter's formation, field and bench; anyone out in this quarter stays out
      const quarters = buildQuarters(format, ids, saved, absences, savedFormations);
      const from = quarters[edit.from - 1];
      const to = quarters[edit.to - 1];
      await saveFormation(game.id, edit.to, from.formation);
      await db.delete(assignments).where(and(eq(assignments.gameId, game.id), eq(assignments.quarter, edit.to)));
      const rows = [
        ...[...from.field]
          .filter(([, id]) => !to.out.has(id))
          .map(([positionNumber, playerId]) => ({
            gameId: game.id,
            playerId,
            positionNumber,
            positionName: positionOnFormation(format, { [edit.to]: from.formation }, edit.to, positionNumber)?.abbreviation ?? null,
            quarter: edit.to,
            isSittingOut: false,
          })),
        ...[...from.bench]
          .filter((id) => !to.out.has(id))
          .map((playerId) => ({ gameId: game.id, playerId, positionNumber: 0, positionName: "SUB", quarter: edit.to, isSittingOut: true })),
      ];
      if (rows.length > 0) await db.insert(assignments).values(rows);
      return {};
    }
    case "clear":
      await clearLineup(game.id);
      return {};
    case "share": {
      const { shareUrl } = await createShareLink(game.id, team.id, userId, origin);
      return { shareUrl };
    }
  }
}

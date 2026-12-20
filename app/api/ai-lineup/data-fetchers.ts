// Data fetching functions for AI lineup API
import type {
  PlayerContext,
  QuarterFormationInfo,
  CurrentLineup,
  AbsentInjuredContext,
  PastGameContext,
  GameFormat
} from './types';

export async function getTeam(teamId: string, userId: string) {
  const { db, teams, teamMembers } = await import('~/db');
  const { eq, and, or, inArray } = await import('drizzle-orm');

  // Same rule as canAccessTeam() in team-access.server.ts, which can't be
  // imported here because route.ts pulls this file into the client graph
  const [team] = await db
    .select()
    .from(teams)
    .where(and(
      eq(teams.id, teamId),
      or(
        eq(teams.coachId, userId),
        inArray(
          teams.id,
          db
            .select({ teamId: teamMembers.teamId })
            .from(teamMembers)
            .where(and(eq(teamMembers.userId, userId), eq(teamMembers.status, 'active')))
        )
      )
    ))
    .limit(1);

  return team;
}

export async function getGame(gameId: string, teamId: string) {
  const { db, games } = await import('~/db');
  const { eq, and } = await import('drizzle-orm');

  const [game] = await db
    .select()
    .from(games)
    .where(and(eq(games.id, gameId), eq(games.teamId, teamId)))
    .limit(1);

  return game;
}

export async function getQuarterFormations(game: any, teamFormat: GameFormat) {
  const { parseGameNotes } = await import('~/utils/game-notes');
  const gameNotes = parseGameNotes(game.notes);
  const quarterFormations = gameNotes.quarterFormations || {};

  const { getDefaultFormationIndex, getFormationsByFormat } = await import('~/utils/formations');
  const formationOptions = getFormationsByFormat(teamFormat);
  const formationKeys = Object.keys(formationOptions);

  const quarterFormationInfo: Record<number, QuarterFormationInfo> = {};

  for (let q = 1; q <= 4; q++) {
    const formationIndex = quarterFormations[q] ?? getDefaultFormationIndex(teamFormat);
    const formationKey = formationKeys[formationIndex];
    const formation = (formationOptions as any)[formationKey || formationKeys[0]];

    quarterFormationInfo[q] = {
      name: formationKey || formationKeys[0],
      positions: formation?.positions || [],
    };
  }

  return quarterFormationInfo;
}

export async function getTeamPlayers(teamId: string) {
  const { db, players } = await import('~/db');
  const { eq, and, gte, isNull, or } = await import('drizzle-orm');
  const { todayISO } = await import('~/utils/dates');

  const teamPlayers = await db
    .select({
      id: players.id,
      name: players.name,
      description: players.description,
      preferredPositions: players.preferredPositions,
    })
    .from(players)
    // Not archived guests (past their last day; see utils/guests.ts). Written
    // out here because this file is also bundled for the browser, so it can't
    // import guests.server.
    .where(and(eq(players.teamId, teamId), or(isNull(players.guestUntil), gte(players.guestUntil, todayISO()))));

  return teamPlayers;
}

export async function getCurrentAssignments(gameId: string) {
  const { db, assignments } = await import('~/db');
  const { eq } = await import('drizzle-orm');

  const currentAssignments = await db
    .select({
      playerId: assignments.playerId,
      positionNumber: assignments.positionNumber,
      positionName: assignments.positionName,
      quarter: assignments.quarter,
      isSittingOut: assignments.isSittingOut,
    })
    .from(assignments)
    .where(eq(assignments.gameId, gameId));

  return currentAssignments;
}

export async function getAbsentInjuredPlayers(gameId: string) {
  const { db, sitOuts } = await import('~/db');
  const { eq, and, inArray } = await import('drizzle-orm');

  // Only absences and injuries; other sit-out reasons are still available to play
  const absentInjuredPlayers = await db
    .select({
      playerId: sitOuts.playerId,
      quarter: sitOuts.quarter,
      reason: sitOuts.reason,
    })
    .from(sitOuts)
    .where(and(eq(sitOuts.gameId, gameId), inArray(sitOuts.reason, ['absent', 'injured'])));

  return absentInjuredPlayers;
}

// Earlier games that have a lineup saved, newest first: before this game's
// date, or earlier the same day (a tournament), never cancelled ones. Up to 7,
// for position history; the prompt shows the newest 5 (see ai-past-games.ts).
export async function getPastGamesAndAssignments(
  teamId: string,
  currentGame: { id: string; gameDate: string; gameTime: string | null }
) {
  const { db, games, assignments, sitOuts } = await import('~/db');
  const { eq, and, lte, ne, desc, inArray, or, isNull } = await import('drizzle-orm');
  const { isEarlierGame, compareNewestFirst } = await import('~/utils/ai-past-games');

  const candidates = await db
    .select({
      id: games.id,
      gameDate: games.gameDate,
      gameTime: games.gameTime,
      opponent: games.opponent,
      notes: games.notes,
    })
    .from(games)
    .where(and(
      eq(games.teamId, teamId),
      lte(games.gameDate, currentGame.gameDate),
      or(isNull(games.status), ne(games.status, 'cancelled'))
    ))
    .orderBy(desc(games.gameDate))
    .limit(30);

  const earlier = candidates.filter(g => isEarlierGame(g, currentGame)).sort(compareNewestFirst);
  const earlierIds = earlier.map(g => g.id);
  if (earlierIds.length === 0) {
    return { pastGames: [], pastAssignments: [], pastBench: [], pastOut: [] };
  }

  const rows = await db
    .select({
      gameId: assignments.gameId,
      playerId: assignments.playerId,
      positionNumber: assignments.positionNumber,
      positionName: assignments.positionName,
      quarter: assignments.quarter,
      isSittingOut: assignments.isSittingOut,
    })
    .from(assignments)
    .where(inArray(assignments.gameId, earlierIds));

  // Games with nobody placed have no lineup to learn from or show
  const withLineup = new Set(rows.filter(r => !r.isSittingOut).map(r => r.gameId));
  const pastGames = earlier.filter(g => withLineup.has(g.id)).slice(0, 7);
  const pastIds = new Set(pastGames.map(g => g.id));

  const pastOut = pastGames.length === 0 ? [] : await db
    .select({ gameId: sitOuts.gameId, playerId: sitOuts.playerId, quarter: sitOuts.quarter, reason: sitOuts.reason })
    .from(sitOuts)
    .where(and(inArray(sitOuts.gameId, [...pastIds]), inArray(sitOuts.reason, ['absent', 'injured'])));

  return {
    pastGames,
    pastAssignments: rows.filter(r => pastIds.has(r.gameId) && !r.isSittingOut),
    pastBench: rows.filter(r => pastIds.has(r.gameId) && r.isSittingOut),
    pastOut,
  };
}

// Each past game written out by quarter, with that quarter's formation and
// position names (numbers mean different spots in different formations).
// Player ids are whatever the rows carry (aliases in the prompt). Out wins
// over the field, and the field over the bench, as in the planner.
export async function buildPastLineups(
  pastGames: { id: string; gameDate: string; gameTime: string | null; opponent: string | null; notes: string | null }[],
  field: { gameId: string; playerId: string; positionNumber: number; quarter: number }[],
  bench: { gameId: string; playerId: string; quarter: number }[],
  out: { gameId: string; playerId: string; quarter: number | null; reason: string | null }[],
  format: GameFormat
) {
  const lineups = [];
  for (const g of pastGames) {
    const formations = await getQuarterFormations(g, format);
    const quarters = [1, 2, 3, 4].map(quarter => {
      const outHere = out.filter(o => o.gameId === g.id && (o.quarter === null || o.quarter === quarter));
      const outIds = new Set(outHere.map(o => o.playerId));
      const positions = formations[quarter]?.positions ?? [];
      const onField = field
        .filter(a => a.gameId === g.id && a.quarter === quarter && !outIds.has(a.playerId))
        .sort((a, b) => a.positionNumber - b.positionNumber)
        .map(a => ({
          position: positions.find((p: any) => p.number === a.positionNumber)?.abbreviation ?? `Pos ${a.positionNumber}`,
          playerId: a.playerId,
        }));
      const fieldIds = new Set(onField.map(f => f.playerId));
      return {
        quarter,
        formation: formations[quarter]?.name ?? '',
        field: onField,
        bench: [...new Set(bench
          .filter(b => b.gameId === g.id && b.quarter === quarter && !outIds.has(b.playerId) && !fieldIds.has(b.playerId))
          .map(b => b.playerId))],
        out: [...new Map(outHere.map(o => [o.playerId, { playerId: o.playerId, reason: o.reason ?? 'absent' }])).values()],
      };
    });
    lineups.push({ gameDate: g.gameDate, gameTime: g.gameTime, opponent: g.opponent ?? 'TBD', quarters });
  }
  return lineups;
}

export function calculatePositionHistory(
  teamPlayers: any[],
  pastAssignments: any[]
): Map<string, Record<string, number>> {
  const positionHistory = new Map<string, Record<string, number>>();

  teamPlayers.forEach(player => {
    positionHistory.set(player.id, {});
  });

  pastAssignments.forEach(assignment => {
    const history = positionHistory.get(assignment.playerId);
    if (!history) return;

    const positionName = assignment.positionName || `Pos${assignment.positionNumber}`;
    history[positionName] = (history[positionName] || 0) + 1;
  });

  return positionHistory;
}

export function buildPlayersContext(
  teamPlayers: any[],
  positionHistory: Map<string, Record<string, number>>
): PlayerContext[] {
  return teamPlayers.map(p => {
    const history = positionHistory.get(p.id) || {};
    const totalAppearances = Object.values(history).reduce((sum, count) => sum + count, 0);

    return {
      id: p.id,
      name: p.name,
      description: p.description || 'No description',
      preferredPositions: p.preferredPositions ? JSON.parse(p.preferredPositions) : [],
      positionHistory: totalAppearances > 0 ? history : null,
    };
  });
}

export function buildCurrentLineup(currentAssignments: any[]): CurrentLineup {
  const currentLineup: CurrentLineup = {};

  for (let q = 1; q <= 4; q++) {
    currentLineup[q] = {};
  }

  currentAssignments.forEach(a => {
    if (!a.isSittingOut && a.quarter) {
      currentLineup[a.quarter][a.positionNumber] = a.playerId;
    }
  });

  return currentLineup;
}

export function buildPastGamesContext(
  pastGames: any[],
  pastAssignments: any[]
): PastGameContext[] {
  return pastGames.map(g => {
    const gameAssignments = pastAssignments.filter(a => a.gameId === g.id);
    const lineup: CurrentLineup = {};

    for (let q = 1; q <= 4; q++) {
      lineup[q] = {};
    }

    gameAssignments.forEach(a => {
      if (a.quarter) {
        lineup[a.quarter][a.positionNumber] = a.playerId;
      }
    });

    return {
      date: g.gameDate,
      opponent: g.opponent,
      lineup,
    };
  });
}

export function buildAbsentInjuredContext(absentInjuredPlayers: any[]): AbsentInjuredContext[] {
  return absentInjuredPlayers.map(p => ({
    playerId: p.playerId,
    quarter: p.quarter,
    reason: p.reason,
  }));
}

// The model sees short aliases ("P1", "P2", ...) instead of player UUIDs:
// fewer tokens, and nothing long for it to copy back wrong. Build the whole
// context from the aliased rows, then map the model's answer back with realId.
export function aliasPlayers<P extends { id: string }>(realPlayers: P[]) {
  const aliasOf = new Map(realPlayers.map((p, i) => [p.id, `P${i + 1}`]));
  const realIdOf = new Map([...aliasOf].map(([id, alias]) => [alias, id]));
  return {
    players: realPlayers.map((p) => ({ ...p, id: aliasOf.get(p.id)! })),
    // Rows for players not on the roster any more are dropped
    rows: <T extends { playerId: string }>(rows: T[]) =>
      rows.filter((r) => aliasOf.has(r.playerId)).map((r) => ({ ...r, playerId: aliasOf.get(r.playerId)! })),
    realId: (alias: string) => realIdOf.get(String(alias)) ?? "",
  };
}

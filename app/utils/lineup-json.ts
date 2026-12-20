// The lineup planner as JSON for the apps (GET and POST
// /api/v1/teams/:teamId/games/:gameId/lineup), so the apps carry none of its
// rules: the format's formations and where each position stands, which
// formation each quarter uses (the saved choice or the format's default), who
// is on the field, on the bench or out, how many quarters each player plays,
// and what changes from one quarter to the next. Pure and unit tested; the rows
// come from lineup-edit.server.ts, which the web planner calls too.

import { getDefaultFormationIndex, getFormationsByFormat, type FormationPosition } from "./formations.ts";
import { calculatePositionChanges, type QuarterLineup } from "./position-changes.ts";

export const LINEUP_QUARTERS = [1, 2, 3, 4] as const;

export type LineupFormat = "7v7" | "9v9" | "11v11";

export type LineupPlayerRow = {
  id: string;
  name: string;
  jerseyNumber: number | null;
  photoUrl: string | null;
  preferredPositions: string | null;
};

export type LineupAssignmentRow = {
  playerId: string;
  positionNumber: number;
  quarter: number | null;
  isSittingOut: boolean | null;
};

export type LineupAbsenceRow = { playerId: string; quarter: number | null; reason: string | null };

export type LineupGame = {
  id: string;
  opponent: string | null;
  gameDate: string;
  gameTime: string | null;
  field: string | null;
  homeAway: string | null;
  status: string | null;
};

export type OutReason = "absent" | "injured";

export function formationList(format: LineupFormat) {
  const set = getFormationsByFormat(format);
  return Object.entries(set).map(([key, formation], index) => ({
    index,
    key,
    name: formation.name,
    positions: formation.positions.map((p: FormationPosition) => ({ number: p.number, x: p.x, y: p.y, abbreviation: p.abbreviation })),
  }));
}

/** The formation index a quarter uses: the saved one if it's still in the set, else the format's default */
export function quarterFormation(format: LineupFormat, saved: Record<string | number, number>, quarter: number) {
  const count = Object.keys(getFormationsByFormat(format)).length;
  const index = saved[quarter];
  return Number.isInteger(index) && index >= 0 && index < count ? index : getDefaultFormationIndex(format);
}

function positionsFor(format: LineupFormat, formationIndex: number) {
  return formationList(format)[formationIndex]?.positions ?? [];
}

export function playerPositions(stored: string | null): string[] {
  if (!stored) return [];
  try {
    const parsed: unknown = JSON.parse(stored);
    return Array.isArray(parsed) ? parsed.filter((p): p is string => typeof p === "string") : [];
  } catch {
    return [];
  }
}

type Quarter = {
  quarter: number;
  formation: number;
  field: Map<number, string>; // position number -> player id
  bench: Set<string>;
  out: Map<string, OutReason>;
};

/**
 * Each quarter as the planner shows it. A player is in one place per quarter:
 * out (absent or injured) wins over everything, then the field, then the
 * bench; anyone else is still to place. Field rows for positions the
 * quarter's formation doesn't have (left from an earlier formation) are
 * dropped, as the planner does.
 */
export function buildQuarters(
  format: LineupFormat,
  playerIds: Set<string>,
  assignments: LineupAssignmentRow[],
  absences: LineupAbsenceRow[],
  savedFormations: Record<string | number, number>,
): Quarter[] {
  return LINEUP_QUARTERS.map((quarter) => {
    const formation = quarterFormation(format, savedFormations, quarter);
    const numbers = new Set(positionsFor(format, formation).map((p) => p.number));
    const out = new Map<string, OutReason>();
    for (const a of absences) {
      if ((a.quarter ?? 1) !== quarter || !playerIds.has(a.playerId)) continue;
      out.set(a.playerId, a.reason === "injured" ? "injured" : "absent");
    }
    const field = new Map<number, string>();
    const placed = new Set<string>();
    const bench = new Set<string>();
    for (const a of assignments) {
      if ((a.quarter ?? 1) !== quarter || !playerIds.has(a.playerId) || out.has(a.playerId)) continue;
      if (a.isSittingOut) continue;
      if (!numbers.has(a.positionNumber) || field.has(a.positionNumber) || placed.has(a.playerId)) continue;
      field.set(a.positionNumber, a.playerId);
      placed.add(a.playerId);
    }
    for (const a of assignments) {
      if ((a.quarter ?? 1) !== quarter || !a.isSittingOut || !playerIds.has(a.playerId)) continue;
      if (out.has(a.playerId) || placed.has(a.playerId)) continue;
      bench.add(a.playerId);
    }
    return { quarter, formation, field, bench, out };
  });
}

/** What changes going into a quarter, the way a coach calls it out: anyone not on the field counts as off it */
export function quarterChanges(from: Quarter, to: Quarter, names: Map<string, string>, allPlayers: string[]) {
  const lineup = (q: Quarter): QuarterLineup => new Map([...q.field].map(([pos, id]) => [pos, { playerId: id, name: names.get(id) ?? "" }]));
  const offField = (q: Quarter) => new Set(allPlayers.filter((id) => ![...q.field.values()].includes(id)));
  const changes = calculatePositionChanges(lineup(from), lineup(to), offField(from), offField(to));
  return {
    comingOn: changes.filter((c) => c.changeType === "new_in").map((c) => ({ playerId: c.playerId, position: c.toPosition ?? null })),
    goingOff: changes.filter((c) => c.changeType === "sitting_out").map((c) => ({ playerId: c.playerId, position: c.fromPosition ?? null })),
    moving: changes
      .filter((c) => c.changeType === "new_position" || c.changeType === "position_swap")
      .map((c) => ({ playerId: c.playerId, from: c.fromPosition ?? null, to: c.toPosition ?? null })),
  };
}

export function lineupJson(input: {
  format: LineupFormat;
  game: LineupGame;
  players: LineupPlayerRow[];
  assignments: LineupAssignmentRow[];
  absences: LineupAbsenceRow[];
  savedFormations: Record<string | number, number>;
  shareUrl: string | null;
  webPath: string;
}) {
  const { format, game } = input;
  const ids = input.players.map((p) => p.id);
  const playerIds = new Set(ids);
  const names = new Map(input.players.map((p) => [p.id, p.name]));
  const quarters = buildQuarters(format, playerIds, input.assignments, input.absences, input.savedFormations);

  const count = (id: string, inQuarter: (q: Quarter) => boolean) => quarters.filter(inQuarter).length;
  const planned = quarters.filter((q) => q.field.size > 0).length;

  return {
    game: {
      id: game.id,
      title: game.opponent ? `vs ${game.opponent}` : "Game",
      opponent: game.opponent,
      date: game.gameDate,
      time: game.gameTime,
      field: game.field,
      homeAway: game.homeAway,
      cancelled: game.status === "cancelled",
    },
    format,
    formations: formationList(format),
    progress: planned === 4 ? "Ready" : planned === 0 ? "Not started" : `${planned} of 4 quarters`,
    players: input.players.map((p) => ({
      id: p.id,
      name: p.name,
      jerseyNumber: p.jerseyNumber,
      photoUrl: p.photoUrl,
      positions: playerPositions(p.preferredPositions),
      quartersOn: count(p.id, (q) => [...q.field.values()].includes(p.id)),
      quartersBench: count(p.id, (q) => q.bench.has(p.id)),
      quartersOut: count(p.id, (q) => q.out.has(p.id)),
    })),
    quarters: quarters.map((q, i) => ({
      quarter: q.quarter,
      formation: q.formation,
      field: [...q.field].sort(([a], [b]) => a - b).map(([position, playerId]) => ({ position, playerId })),
      bench: ids.filter((id) => q.bench.has(id)),
      out: ids.filter((id) => q.out.has(id)).map((id) => ({ playerId: id, reason: q.out.get(id)! })),
      changes: i === 0 ? null : quarterChanges(quarters[i - 1], q, names, ids),
    })),
    shareUrl: input.shareUrl,
    webPath: input.webPath,
  };
}

export type LineupJson = ReturnType<typeof lineupJson>;

/** One change the app asks for, checked before anything is written */
export type LineupEdit =
  | { action: "assign"; quarter: number; playerId: string; position: number }
  | { action: "bench"; quarter: number; playerId: string }
  | { action: "unplace"; quarter: number; playerId: string }
  | { action: "out"; quarters: number[]; playerId: string; reason: OutReason }
  | { action: "back"; quarter: number; playerId: string }
  | { action: "formation"; quarter: number; formation: number }
  | { action: "copy"; from: number; to: number }
  | { action: "clear" }
  | { action: "share" };

const isQuarter = (q: unknown): q is number => typeof q === "number" && Number.isInteger(q) && q >= 1 && q <= 4;

/** The app's body as one edit, or the reason it's refused. Player ids are checked against the team by the caller. */
export function readLineupEdit(body: unknown, format: LineupFormat): LineupEdit | { error: string } {
  if (!body || typeof body !== "object") return { error: "Send an action." };
  const b = body as Record<string, unknown>;
  const playerId = typeof b.playerId === "string" ? b.playerId : null;
  const needPlayer = () => (playerId ? null : { error: "Pick a player." });
  const formations = formationList(format);
  switch (b.action) {
    case "assign": {
      if (!isQuarter(b.quarter)) return { error: "Pick a quarter from 1 to 4." };
      const missing = needPlayer();
      if (missing) return missing;
      return { action: "assign", quarter: b.quarter, playerId: playerId!, position: Number(b.position) };
    }
    case "bench":
    case "unplace":
    case "back": {
      if (!isQuarter(b.quarter)) return { error: "Pick a quarter from 1 to 4." };
      return needPlayer() ?? { action: b.action, quarter: b.quarter, playerId: playerId! };
    }
    case "out": {
      const quarters = Array.isArray(b.quarters) ? [...new Set(b.quarters)] : [];
      if (quarters.length === 0 || !quarters.every(isQuarter)) return { error: "Pick the quarters they'll miss." };
      if (b.reason !== "absent" && b.reason !== "injured") return { error: "Say whether they're absent or injured." };
      return needPlayer() ?? { action: "out", quarters: (quarters as number[]).sort(), playerId: playerId!, reason: b.reason };
    }
    case "formation": {
      if (!isQuarter(b.quarter)) return { error: "Pick a quarter from 1 to 4." };
      const index = b.formation;
      if (typeof index !== "number" || !formations[index]) return { error: "That formation isn't one this format has." };
      return { action: "formation", quarter: b.quarter, formation: index };
    }
    case "copy": {
      if (!isQuarter(b.from) || !isQuarter(b.to) || b.from === b.to) return { error: "Pick two different quarters." };
      return { action: "copy", from: b.from, to: b.to };
    }
    case "clear":
    case "share":
      return { action: b.action };
    default:
      return { error: "That isn't something the lineup can do." };
  }
}

/** The position must be on the quarter's formation */
export function positionOnFormation(format: LineupFormat, savedFormations: Record<string | number, number>, quarter: number, position: number) {
  const formation = formationList(format)[quarterFormation(format, savedFormations, quarter)];
  return formation?.positions.find((p) => p.number === position) ?? null;
}

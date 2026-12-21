// Earlier games' lineups for the AI Assistant Coach's prompt: which games came
// before this one (an earlier kickoff the same day counts, as at a tournament),
// newest first, and how they're written out so "last game" means one game.
// Pure: tested in ai-past-games.test.ts.

export type GameWhen = { id: string; gameDate: string; gameTime: string | null };

/** Whether `other` kicked off before `current`. Same day counts only when both have a time. */
export function isEarlierGame(other: GameWhen, current: GameWhen): boolean {
  if (other.id === current.id) return false;
  if (other.gameDate !== current.gameDate) return other.gameDate < current.gameDate;
  return !!other.gameTime && !!current.gameTime && other.gameTime < current.gameTime;
}

/** Newest first: by date, then by time (a game with no time sorts before timed games that day). */
export function compareNewestFirst(a: GameWhen, b: GameWhen): number {
  if (a.gameDate !== b.gameDate) return a.gameDate < b.gameDate ? 1 : -1;
  const at = a.gameTime ?? "";
  const bt = b.gameTime ?? "";
  return at === bt ? 0 : at < bt ? 1 : -1;
}

export type PastQuarter = {
  quarter: number;
  formation: string;
  field: { position: string; playerId: string }[];
  bench: string[];
  out: { playerId: string; reason: string }[];
};

export type PastGameLineup = {
  gameDate: string;
  gameTime: string | null;
  opponent: string;
  quarters: PastQuarter[];
};

const DAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];

/** "Sat Dec 19, 1:15 PM", or without the time when there isn't one. */
export function gameWhenLabel(gameDate: string, gameTime: string | null): string {
  const [y, m, d] = gameDate.split("-").map(Number);
  const day = new Date(Date.UTC(y, m - 1, d));
  let label = `${DAYS[day.getUTCDay()]} ${MONTHS[m - 1]} ${d}`;
  const t = gameTime?.match(/^(\d{1,2}):(\d{2})/);
  if (t) {
    const h = Number(t[1]);
    label += `, ${h % 12 || 12}:${t[2]} ${h < 12 ? "AM" : "PM"}`;
  }
  return label;
}

/**
 * The prompt's past games section. `nameOf` turns a player id (an alias like
 * "P3") into a name; players it doesn't know (left the team) are skipped.
 */
export function pastGamesSection(
  games: PastGameLineup[],
  nameOf: (playerId: string) => string | undefined,
  current: { gameDate: string; gameTime: string | null; opponent: string },
): string {
  const thisGame = `THIS GAME: ${gameWhenLabel(current.gameDate, current.gameTime)} vs ${current.opponent}`;
  if (games.length === 0) {
    return `${thisGame}\n\nPAST GAMES: none of this team's earlier games has a lineup saved. If the coach asks about a previous game's lineup, say there isn't one saved yet.`;
  }
  const who = (id: string) => {
    const name = nameOf(id);
    return name ? `${name} (${id})` : null;
  };
  const blocks = games.map((g, i) => {
    const title = `${i === 0 ? "PREVIOUS GAME" : `Game ${i + 1} back`}: ${gameWhenLabel(g.gameDate, g.gameTime)} vs ${g.opponent}`;
    const quarters = g.quarters
      .filter((q) => q.field.length > 0)
      .map((q) => {
        const field = q.field.map((f) => (who(f.playerId) ? `${f.position} ${who(f.playerId)}` : null)).filter(Boolean);
        const bench = q.bench.map(who).filter(Boolean);
        const out = q.out.map((o) => (who(o.playerId) ? `${who(o.playerId)} ${o.reason}` : null)).filter(Boolean);
        let line = `  Q${q.quarter} (${q.formation}): ${field.join(", ")}`;
        if (bench.length > 0) line += ` | Bench: ${bench.join(", ")}`;
        if (out.length > 0) line += ` | Out: ${out.join(", ")}`;
        return line;
      });
    return [title, ...quarters].join("\n");
  });
  return [
    thisGame,
    "",
    "PAST GAMES' LINEUPS, newest first. These are saved lineups you can read. When the coach says the last game, previous game or last week, they mean PREVIOUS GAME below. If they ask to reuse or start from one, copy it as closely as this game's formations and available players allow, and say what you had to change.",
    "",
    blocks.join("\n\n"),
  ].join("\n");
}

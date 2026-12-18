// The coach Roster as JSON for the apps (GET /api/v1/teams/:teamId/players and
// the add and edit player forms), in the web's words, so the apps carry none of
// its rules: who's a guest and until when, past guests, which positions the
// team's format has, and what a saved photo address may be. Pure and unit
// tested; the rows come from roster.server.ts, which the web pages call too.

import { absoluteUrl } from "./feed-json.ts";
import { addDays, formatGameDate } from "./dates.ts";
import { defaultGuestUntil, guestLabel, guestStatus, isArchivedGuest, shortDay, type GuestStatus } from "./guests.ts";
import { getImageUrl } from "./image.ts";
import type { AdultContactsForm } from "./player-contacts.ts";

/** A players row as roster.server.ts reads it */
export type RosterPlayerRow = {
  id: string;
  name: string;
  jerseyNumber: number | null;
  description: string | null;
  profilePicture: string | null;
  preferredPositions: string | null;
  guestUntil: string | null;
};

/** A position the team's format has, from the positions table */
export type PositionRow = { abbreviation: string; fullName: string; category: string };

/** Stored as a JSON array of abbreviations; anything else reads as none */
export function playerPositions(stored: string | null): string[] {
  if (!stored) return [];
  try {
    const parsed: unknown = JSON.parse(stored);
    return Array.isArray(parsed) ? parsed.filter((p): p is string => typeof p === "string") : [];
  } catch {
    return [];
  }
}

export function photoUrl(stored: string | null, origin: string) {
  const path = getImageUrl(stored);
  return path ? absoluteUrl(path, origin) : null;
}

/** One row of the roster list */
export function rosterPlayerJson(p: RosterPlayerRow, today: string, origin: string) {
  return {
    id: p.id,
    name: p.name,
    jerseyNumber: p.jerseyNumber,
    description: p.description,
    photoUrl: photoUrl(p.profilePicture, origin),
    positions: playerPositions(p.preferredPositions),
    /** "Guest until Sun, Dec 21", "Guest, last day today", "Guest, ended Dec 14", or null */
    guestLabel: guestLabel(p.guestUntil, today),
  };
}

/** The Roster page: current players by name, then past guests (their last day is over) */
export function rosterJson(
  rows: RosterPlayerRow[],
  opts: { today: string; origin: string; adult: boolean; importPath: string }
) {
  const { today, origin, adult } = opts;
  const byName = [...rows].sort((a, b) => a.name.localeCompare(b.name));
  return {
    players: byName.filter((p) => !isArchivedGuest(p.guestUntil, today)).map((p) => rosterPlayerJson(p, today, origin)),
    pastGuests: byName.filter((p) => isArchivedGuest(p.guestUntil, today)).map((p) => rosterPlayerJson(p, today, origin)),
    /** The web Roster, where importing from a file stays (decided 2026-12-18) */
    importPath: opts.importPath,
    words: {
      empty: "Add players one at a time here, or import a roster from a photo, PDF or CSV file on the web.",
      pastGuests: adult
        ? "They no longer see the team. Open one to bring them back."
        : "Their families no longer see the team. Open one to bring them back.",
    },
  };
}

const CATEGORY_LABELS: Record<string, string> = {
  goalkeeper: "Goalkeepers",
  defender: "Defenders",
  midfielder: "Midfielders",
  forward: "Forwards",
};

/** The format's positions in their table order, grouped as the web form shows them */
export function positionGroups(rows: PositionRow[]) {
  const groups: { label: string; positions: { abbreviation: string; name: string }[] }[] = [];
  const byCategory = new Map<string, (typeof groups)[number]>();
  for (const r of rows) {
    let group = byCategory.get(r.category);
    if (!group) {
      group = { label: CATEGORY_LABELS[r.category] ?? `${r.category[0]?.toUpperCase() ?? ""}${r.category.slice(1)}s`, positions: [] };
      byCategory.set(r.category, group);
      groups.push(group);
    }
    if (!group.positions.some((p) => p.abbreviation === r.abbreviation)) group.positions.push({ abbreviation: r.abbreviation, name: r.fullName });
  }
  return groups;
}

/** The positions picked that the format has, each once, in the format's order */
export function checkPositions(picked: string[], rows: PositionRow[]): { positions: string[] } | { error: string } {
  const known = rows.map((r) => r.abbreviation);
  const unknown = picked.find((p) => !known.includes(p));
  if (unknown) return { error: `${unknown} isn't a position in this team's format.` };
  return { positions: known.filter((p, i) => picked.includes(p) && known.indexOf(p) === i) };
}

/**
 * A photo the app uploaded (POST /players/photo, then the file host's answer):
 * only an https address on UploadThing's file hosts, so the API never stores
 * a link to somewhere else.
 */
export function isUploadedPhotoUrl(url: string) {
  let u: URL;
  try {
    u = new URL(url);
  } catch {
    return false;
  }
  const hostOk = u.hostname === "utfs.io" || u.hostname.endsWith(".ufs.sh");
  return u.protocol === "https:" && hostOk && u.pathname.startsWith("/f/") && u.pathname.length > 3 && !u.username && !u.password;
}

/** The add and edit player form: the player (null when adding) and its choices */
export function playerFormJson(opts: {
  player: (RosterPlayerRow & { contacts: AdultContactsForm | null }) | null;
  positions: PositionRow[];
  adult: boolean;
  today: string;
  origin: string;
}) {
  const { player, today, adult } = opts;
  const status: GuestStatus = player ? guestStatus(player.guestUntil, today) : "regular";
  const firstName = player?.name.split(" ")[0] ?? "";
  return {
    player: player && {
      id: player.id,
      name: player.name,
      jerseyNumber: player.jerseyNumber,
      description: player.description,
      photoUrl: photoUrl(player.profilePicture, opts.origin),
      positions: playerPositions(player.preferredPositions),
      guestUntil: player.guestUntil,
      guestStatus: status,
      guestLabel: guestLabel(player.guestUntil, today),
      /** Adult teams: the player's own email and phone, and one emergency contact */
      contacts: adult ? player.contacts ?? { email: "", phone: "", emergencyName: "", emergencyPhone: "", emergencyEmail: "" } : null,
    },
    adult,
    positionGroups: positionGroups(opts.positions),
    /** The last day a new guest starts on: the coming Sunday */
    suggestedGuestUntil: defaultGuestUntil(today),
    today,
    words: {
      guest: adult
        ? "With the team for a short time. They get every message and announcement, see the schedule only up to the last day, and lose the team after it."
        : "With the team for a short time. Their family gets every message and announcement, sees the schedule only up to the last day, and loses the team after it.",
      lastDay: "The last day counts. After it, they move to Past guests on the roster. You can change it any time.",
      /** Shown on an archived guest */
      archived:
        status === "archived" && player?.guestUntil
          ? `${firstName} was a guest until ${formatGameDate(player.guestUntil, { weekday: "long", month: "long", day: "numeric" })}, so ${adult ? "they" : "their family"} no longer ${adult ? "see" : "sees"} the team. To bring them back, pick a new last day or turn off Guest player, then save and invite ${adult ? "them" : "the family"} again.`
          : null,
      /** Shown beside End guest access now, on a current guest only */
      endGuest: status === "guest" ? `Their last day becomes ${shortDay(addDays(today, -1))}.` : null,
      notes: "Strengths, preferences, or anything else worth remembering on game day.",
      positions: "Positions this player prefers or is strong at. Used when planning rotations.",
    },
  };
}

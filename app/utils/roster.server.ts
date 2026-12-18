// The coach Roster: listing players, adding and editing one, ending a guest's
// time and removing a player. The web pages (team.roster*.tsx,
// team.player.remove.tsx) and the apps' API (api.v1.teams.players*.ts) both
// call these, so the rules live in one place. Access is checked by the caller.

import { and, eq, or } from "drizzle-orm";
import { assignments, contacts, db, eventJobSignups, guardians, ledgerShares, players, positions, rsvps, sitOuts, taskAssignments } from "~/db";
import { addDays, todayISO } from "~/utils/dates";
import { guestStatus, parseGuestForm } from "~/utils/guests";
import { hasLedgerHistory } from "~/utils/ledger.server";
import { parseAdultContacts, readAdultContactsForm, type AdultContactsField, type AdultContactsForm } from "~/utils/player-contacts";
import { readGuestFields } from "~/components/GuestFields";
import { emailTakenError, getAdultContacts, saveAdultContacts } from "~/utils/player-contacts.server";
import { deletePlayerImage } from "~/utils/upload.server";
import type { PositionRow, RosterPlayerRow } from "~/utils/roster-json";

const rosterColumns = {
  id: players.id,
  name: players.name,
  jerseyNumber: players.jerseyNumber,
  description: players.description,
  profilePicture: players.profilePicture,
  preferredPositions: players.preferredPositions,
  guestUntil: players.guestUntil,
};

/** Every player on the team, past guests included, by name */
export async function listRoster(teamId: string): Promise<RosterPlayerRow[]> {
  return db.select(rosterColumns).from(players).where(eq(players.teamId, teamId)).orderBy(players.name);
}

export async function findRosterPlayer(teamId: string, playerId: string): Promise<RosterPlayerRow | null> {
  const [row] = await db.select(rosterColumns).from(players).where(and(eq(players.id, playerId), eq(players.teamId, teamId))).limit(1);
  return row ?? null;
}

/** The player with their own email and emergency contact on an adult team */
export async function rosterPlayerWithContacts(teamId: string, playerId: string, adult: boolean) {
  const player = await findRosterPlayer(teamId, playerId);
  if (!player) return null;
  return { ...player, contacts: adult ? await getAdultContacts(player.id) : null };
}

/** The positions a format has, in number order */
export async function rosterPositions(format: "7v7" | "9v9" | "11v11"): Promise<PositionRow[]> {
  return db
    .select({ abbreviation: positions.abbreviation, fullName: positions.fullName, category: positions.category })
    .from(positions)
    .where(or(eq(positions.format, "all"), eq(positions.format, format)))
    .orderBy(positions.number);
}

export type PlayerInput = {
  name: string;
  jerseyNumber: number | null;
  description: string | null;
  positions: string[];
  /** keep: leave the photo; set: a new address; remove: no photo */
  photo: { kind: "keep" } | { kind: "set"; url: string } | { kind: "remove" };
  guest: { guest: boolean; lastDay: string };
  /** Adult teams only: the player's own email and phone, and an emergency contact */
  contacts: AdultContactsForm | null;
};

/** The web's add and edit player forms, read into a PlayerInput */
export function playerInputFromForm(formData: FormData, adult: boolean): PlayerInput {
  const jersey = String(formData.get("jerseyNumber") ?? "").trim();
  const photoUrl = String(formData.get("profilePictureUrl") ?? "");
  return {
    name: String(formData.get("name") ?? ""),
    jerseyNumber: jersey ? parseInt(jersey, 10) : null,
    description: String(formData.get("description") ?? ""),
    positions: formData.getAll("positions").map(String),
    photo:
      formData.get("removeCurrentPicture") === "true"
        ? { kind: "remove" }
        : photoUrl
          ? { kind: "set", url: photoUrl }
          : { kind: "keep" },
    guest: readGuestFields(formData),
    contacts: adult ? readAdultContactsForm(formData) : null,
  };
}

export type SaveResult =
  | { playerId: string; guestUntil: string | null }
  | { error: string; field?: AdultContactsField | "name" | "guestUntil" }
  | { missing: true };

/**
 * Adds a player (playerId null) or saves one. On an adult team the player's
 * own email must be theirs alone on the team; a new email moves their sign-in
 * to it at once, since access is read from the contact.
 */
export async function savePlayer(team: { id: string; kind: string | null }, playerId: string | null, input: PlayerInput): Promise<SaveResult> {
  const name = input.name.trim();
  if (!name) return { error: "Player name is required", field: "name" };

  const existing = playerId ? await findRosterPlayer(team.id, playerId) : null;
  if (playerId && !existing) return { missing: true };

  const guest = parseGuestForm(input.guest, todayISO(), existing?.guestUntil ?? null);
  if ("error" in guest) return { error: guest.error, field: "guestUntil" };

  const adult = team.kind === "adult";
  const parsed = adult && input.contacts ? parseAdultContacts(input.contacts) : null;
  if (parsed && "error" in parsed) return { error: parsed.error, field: parsed.field };
  if (parsed) {
    const taken = await emailTakenError(team.id, parsed.values.email, playerId ?? undefined);
    if (taken) return { error: taken, field: "email" };
  }

  // Old photos stored in public/ are deleted when replaced; uploaded ones stay where they are
  let profilePicture = existing?.profilePicture ?? null;
  if (input.photo.kind !== "keep") {
    if (profilePicture?.startsWith("/images/")) await deletePlayerImage(profilePicture);
    profilePicture = input.photo.kind === "set" ? input.photo.url : null;
  }

  const values = {
    name,
    jerseyNumber: input.jerseyNumber,
    description: input.description?.trim() || null,
    preferredPositions: input.positions.length > 0 ? JSON.stringify(input.positions) : null,
    profilePicture,
    guestUntil: guest.guestUntil,
  };
  let id = playerId;
  if (id) {
    await db.update(players).set(values).where(and(eq(players.id, id), eq(players.teamId, team.id)));
  } else {
    const [created] = await db.insert(players).values({ teamId: team.id, ...values }).returning({ id: players.id });
    id = created.id;
  }
  if (parsed) await saveAdultContacts(team.id, id, name, parsed.values);
  return { playerId: id, guestUntil: guest.guestUntil };
}

/** End a current guest's time now: yesterday becomes their last day, so they're archived today */
export async function endGuestNow(teamId: string, playerId: string): Promise<"done" | "missing" | "not-guest"> {
  const player = await findRosterPlayer(teamId, playerId);
  if (!player) return "missing";
  const today = todayISO();
  if (guestStatus(player.guestUntil, today) !== "guest") return "not-guest";
  await db.update(players).set({ guestUntil: addDays(today, -1) }).where(eq(players.id, playerId));
  return "done";
}

export type RemoveResult = { removed: string } | { error: string; status: 404 | 409 | 500 };

/**
 * Takes a player off the team: their parent links, RSVPs, task checkmarks, job
 * spots and uninvoiced shares go with them; their contacts stay as general team
 * contacts. A player with money history or saved lineups stays (the ledger and
 * the lineups have to outlive the roster).
 */
export async function removePlayer(teamId: string, playerId: string): Promise<RemoveResult> {
  const player = await findRosterPlayer(teamId, playerId);
  if (!player) return { error: "That player isn't on this team.", status: 404 };

  if (await hasLedgerHistory(playerId)) {
    return { error: `${player.name} has money history on this team (charges or payments), so they can't be removed.`, status: 409 };
  }
  const [lineup] = await db.select({ id: assignments.id }).from(assignments).where(eq(assignments.playerId, playerId)).limit(1);
  const [sitOut] = lineup ? [] : await db.select({ id: sitOuts.id }).from(sitOuts).where(eq(sitOuts.playerId, playerId)).limit(1);
  if (lineup || sitOut) {
    return { error: `${player.name} is in saved lineups, so they can't be removed.`, status: 409 };
  }

  try {
    // All or nothing: anything else still pointing at the player stops the delete
    await db.transaction(async (tx) => {
      await tx.delete(guardians).where(eq(guardians.playerId, playerId));
      await tx.delete(rsvps).where(eq(rsvps.playerId, playerId));
      await tx.delete(taskAssignments).where(eq(taskAssignments.playerId, playerId));
      // Jobs they were down for open back up
      await tx.delete(eventJobSignups).where(eq(eventJobSignups.playerId, playerId));
      // Shares on expenses never invoiced (anything invoiced is ledger history, refused above)
      await tx.delete(ledgerShares).where(eq(ledgerShares.playerId, playerId));
      await tx.update(contacts).set({ playerId: null }).where(eq(contacts.playerId, playerId));
      await tx.delete(players).where(and(eq(players.id, playerId), eq(players.teamId, teamId)));
    });
  } catch (error) {
    console.error("Error removing player:", error);
    return { error: "Failed to remove player. Please try again.", status: 500 };
  }
  if (player.profilePicture) await deletePlayerImage(player.profilePicture);
  return { removed: player.name };
}

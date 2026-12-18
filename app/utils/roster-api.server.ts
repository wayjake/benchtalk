// What the Roster's API routes (api.v1.teams.players*.ts) share: reading an
// add or edit player body into the web's PlayerInput, and the form's JSON.
// The rules themselves are in roster.server.ts, which the web pages call too.

import { z } from "zod";
import { apiError, readBody } from "~/utils/api.server";
import { todayISO } from "~/utils/dates";
import { checkPositions, isUploadedPhotoUrl, playerFormJson, photoUrl } from "~/utils/roster-json";
import { rosterPlayerWithContacts, rosterPositions, type PlayerInput } from "~/utils/roster.server";

type StaffTeam = { id: string; kind: string | null; format: "7v7" | "9v9" | "11v11"; code: string };

const text = (max: number) => z.string().max(max);
const Contacts = z.object({
  email: text(200).default(""),
  phone: text(200).default(""),
  emergencyName: text(200).default(""),
  emergencyPhone: text(200).default(""),
  emergencyEmail: text(200).default(""),
});

// photoUrl: left out keeps the photo, null takes it off, an address is a new
// one the app just uploaded (POST /players/photo, then the file host's ufsUrl)
const PlayerBody = z.object({
  name: text(100),
  jerseyNumber: z.number().int().nullable().default(null),
  description: text(2000).nullable().default(null),
  positions: z.array(text(10)).max(20).default([]),
  photoUrl: text(1000).nullable().optional(),
  guestUntil: z.string().max(10).nullable().default(null),
  contacts: Contacts.nullable().optional(),
});

const fieldError = (message: string, field: string) => apiError(400, "bad_request", message, { field });

/** The body as the web's form would send it, or a 400 thrown that names the field */
export async function readPlayerInput(request: Request, team: StaffTeam, current: { profilePicture: string | null } | null): Promise<PlayerInput> {
  const b = await readBody(request, PlayerBody);
  if (b.jerseyNumber !== null && (b.jerseyNumber < 0 || b.jerseyNumber > 99)) throw fieldError("Jersey numbers go from 0 to 99.", "jerseyNumber");
  const positions = checkPositions(b.positions, await rosterPositions(team.format));
  if ("error" in positions) throw fieldError(positions.error, "positions");

  let photo: PlayerInput["photo"] = { kind: "keep" };
  if (b.photoUrl === null) photo = current?.profilePicture ? { kind: "remove" } : { kind: "keep" };
  else if (b.photoUrl !== undefined) {
    // The app may send back the address it was given; that's no change
    const same = current && photoUrl(current.profilePicture, new URL(request.url).origin) === b.photoUrl;
    if (!same && !isUploadedPhotoUrl(b.photoUrl)) throw fieldError("That photo didn't upload. Try again.", "photoUrl");
    if (!same) photo = { kind: "set", url: b.photoUrl };
  }

  return {
    name: b.name,
    jerseyNumber: b.jerseyNumber,
    description: b.description,
    positions: positions.positions,
    photo,
    guest: { guest: b.guestUntil !== null, lastDay: b.guestUntil ?? "" },
    // Adult teams only; left out keeps what's saved (savePlayer writes contacts only when given)
    contacts: team.kind === "adult" ? (b.contacts ?? null) : null,
  };
}

/** The add (playerId null) or edit player form; null when the player isn't on the team */
export async function playerForm(request: Request, team: StaffTeam, playerId: string | null) {
  const adult = team.kind === "adult";
  const player = playerId ? await rosterPlayerWithContacts(team.id, playerId, adult) : null;
  if (playerId && !player) return null;
  return playerFormJson({
    player,
    positions: await rosterPositions(team.format),
    adult,
    today: todayISO(),
    origin: new URL(request.url).origin,
  });
}

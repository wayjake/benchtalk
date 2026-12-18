import { and, eq, inArray, isNotNull, notInArray, sql } from "drizzle-orm";
import { db, contacts, players } from "~/db";
import { linkingContact } from "~/utils/access-filters.server";
import { currentPlayer } from "~/utils/guests.server";
import { getStaffRoles, removeFromStaff, setStaffRole } from "~/utils/team-access.server";
import { inviteFamily, listFamilies, type Family } from "~/utils/parent-invites.server";
import {
  deleteFamily,
  getHousehold,
  saveHousehold,
  sendCoachInvite,
  setGuardianRole,
  staffAccountFor,
  type GuardianInput,
} from "~/utils/family-admin.server";
import { normalizeEmail } from "~/utils/invites.server";
import { parseStaffRole, staffRoleLabel } from "~/utils/team-roles";
import { defaultGuestUntil, parseGuestForm } from "~/utils/guests";
import { familiesJson, familyDetailJson, householdFormJson, inviteAction } from "~/utils/families-json";
import { familyKey } from "~/utils/groups.server";
import { findFamily, getFamilyContext } from "~/utils/family-context.server";
import { isEmailConfigured } from "~/utils/email.server";
import { todayISO } from "~/utils/dates";
import { teamWords, type TeamKind } from "~/utils/team-words";

// The Families page and Edit family, for the web and the apps (22g): who's on
// the app, inviting them, their team role, and saving a household. Callers
// check the team's staff access first; owner-only steps are checked here.

type Team = { id: string; name: string; coachId: string; kind: TeamKind };
type Inviter = { id: string; name: string | null; email: string };
export type Refusal = { error: string; status: 400 | 403 | 404 };

export type FamilyRow = Family & {
  account: { userId: string; staffRole: ReturnType<typeof parseStaffRole>; isOwner: boolean } | null;
};

// Families still waiting for a first (or fresh) invite. A parent invited as
// staff gets their coach invite again, which only the owner can send.
export const needsInvite = (f: Family, isOwner: boolean) =>
  (f.status === "not-invited" || f.status === "expired") && (!f.staffInvite || isOwner);

/** Every family on the team with their account and staff role, and the players no one can be invited for yet */
export async function familiesView(request: Request, team: Team, isOwner: boolean) {
  const staffRoles = await getStaffRoles(team.id);
  const families: FamilyRow[] = (await listFamilies(request, team.id)).map((f) => {
    const account = staffAccountFor(f.userIds, staffRoles);
    return {
      ...f,
      // A coach invite link is the owner's to share, like on Settings
      inviteUrl: f.staffInvite && !isOwner ? null : f.inviteUrl,
      account: account ? { userId: account, staffRole: staffRoles.get(account) ?? null, isOwner: account === team.coachId } : null,
    };
  });

  // Players with no family email can't be invited until the coach adds one
  const withEmail = await db
    .selectDistinct({ id: contacts.playerId })
    .from(contacts)
    // Only contacts that can be invited: an email, and the kind's (an adult player's own)
    .where(and(eq(contacts.teamId, team.id), isNotNull(contacts.playerId), sql`trim(${contacts.email}) <> ''`, linkingContact()));
  const ids = withEmail.map((r) => r.id!).filter(Boolean);
  const missing = await db
    .select({ id: players.id, name: players.name })
    .from(players)
    .where(and(eq(players.teamId, team.id), currentPlayer(), ids.length ? notInArray(players.id, ids) : undefined))
    .orderBy(players.name);

  return { families, missing, toInvite: families.filter((f) => needsInvite(f, isOwner)).length };
}

export type InviteOutcome = { email: string; result: "sent" | "link-only" | "linked" | "no-players"; url?: string; linkedCount?: number };

/** Invites one family, or (`"all"`) every family still waiting for one */
export async function inviteFamilies({
  request,
  team,
  inviter,
  isOwner,
  which,
}: {
  request: Request;
  team: Team;
  inviter: Inviter;
  isOwner: boolean;
  which: { email: string } | "all";
}): Promise<{ outcomes: InviteOutcome[] } | Refusal> {
  const families = await listFamilies(request, team.id);
  let emails: string[];
  if (which === "all") {
    emails = families.filter((f) => needsInvite(f, isOwner)).map((f) => f.email);
  } else {
    const email = normalizeEmail(which.email);
    if (!families.some((f) => f.email === email)) return { error: "That family isn't on this team.", status: 404 };
    emails = [email];
  }

  const outcomes: InviteOutcome[] = [];
  for (const email of emails) {
    const family = families.find((f) => f.email === email);
    // Invited as staff: resend that invite rather than a parent invite on top
    if (family?.staffInvite && family.status !== "joined") {
      if (!isOwner) return { error: "Only the team owner can resend a coach invite.", status: 403 };
      const result = await sendCoachInvite({ request, team, email: family.email, role: family.staffInvite, owner: inviter });
      if (result) outcomes.push({ email, result });
      continue;
    }
    const outcome = await inviteFamily({ request, teamId: team.id, email, invitedBy: inviter });
    outcomes.push({ email, ...outcome });
  }
  return { outcomes };
}

/** What a batch of invites did, in a sentence */
export function inviteSummary(outcomes: { result: InviteOutcome["result"]; linkedCount?: number }[]) {
  const sent = outcomes.filter((o) => o.result === "sent").length;
  const linkOnly = outcomes.filter((o) => o.result === "link-only").length;
  const linked = outcomes.filter((o) => o.result === "linked");
  const parts: string[] = [];
  if (sent) parts.push(`Emailed ${sent} ${sent === 1 ? "invite" : "invites"}.`);
  if (linkOnly) parts.push(`${linkOnly} ${linkOnly === 1 ? "invite is" : "invites are"} ready: copy the link${linkOnly === 1 ? "" : "s"} below and send ${linkOnly === 1 ? "it" : "them"} yourself.`);
  if (linked.length) parts.push(`Linked ${linked.reduce((n, o) => n + (o.linkedCount ?? 0), 0)} more ${linked.length === 1 ? "player" : "players"} to families already on the app.`);
  return parts.join(" ") || "Nothing to do.";
}

/** The owner gives a family already on the app a staff role, or (`"parent"`) takes it away */
export async function setFamilyRole({
  team,
  owner,
  isOwner,
  email,
  value,
}: {
  team: Team;
  owner: Inviter;
  isOwner: boolean;
  email: string;
  value: string | null;
}): Promise<{ roleChanged: string } | Refusal> {
  if (!isOwner) return { error: "Only the team owner can change team roles.", status: 403 };
  const staffRole = parseStaffRole(value);
  if (!staffRole && value !== "parent") return { error: "Pick a role", status: 400 };

  const family = (await listFamilies(null, team.id)).find((f) => f.email === normalizeEmail(email));
  const userId = family ? staffAccountFor(family.userIds, await getStaffRoles(team.id)) : null;
  if (!family || !userId) return { error: "That family isn't on the app yet. Invite them first.", status: 400 };
  const who = family.parentNames[0] ?? family.email;

  if (!staffRole) {
    if (userId === team.coachId) return { error: "You own this team, so you're always on the staff", status: 400 };
    await removeFromStaff(team.id, userId);
    return { roleChanged: `${who} is a ${teamWords(team.kind).parent} only now, without coach access.` };
  }
  await setStaffRole(team.id, userId, staffRole, owner.id);
  return {
    roleChanged: `${who} is now ${staffRoleLabel(staffRole).toLowerCase()}. They'll find the coach view from the ${team.kind === "adult" ? "app" : "family app"}.`,
  };
}

// ---------------------------------------------------------------------------
// Edit family: one household (every parent or guardian of the same kids)

export type HouseholdGuardianInput = GuardianInput & {
  /** A staff role, "parent", or null to leave their role alone. Only the owner's counts. */
  role: string | null;
};

export type GuestChoice = { playerId: string; guest: boolean; lastDay: string };

export type SavedHousehold = {
  /** The household's emails after saving, the one it was opened with first when it's kept */
  emails: string[];
  /** What happened to each role the owner changed */
  roleNotes: string[];
  /** Invites sent with "Save and invite", coach invites included */
  invited: { sent: number; linkOnly: number } | null;
};

/**
 * Saves a household or nothing (saveHousehold checks everything first), then
 * the players' guest days, then the owner's role changes, then, with
 * `invite`, invites every parent who hasn't had a working invite yet.
 * `guests` lists only the players whose guest choice was shown; anyone else's
 * guest days stay as they are.
 */
export async function saveFamilyHousehold({
  request,
  team,
  actor,
  isOwner,
  guardians: input,
  playerIds,
  guests,
  invite,
}: {
  request: Request;
  team: Team;
  actor: Inviter;
  isOwner: boolean;
  guardians: HouseholdGuardianInput[];
  playerIds: string[];
  guests: GuestChoice[];
  invite: boolean;
}): Promise<SavedHousehold | Refusal> {
  if (team.kind === "adult") return { error: "An adult team's players are edited on Edit player.", status: 400 };

  // Roles are checked against the household as it was before saving
  const firstEmail = input.find((g) => g.originalEmail)?.originalEmail;
  const before = firstEmail ? await getHousehold(team.id, firstEmail, team.coachId) : null;

  const guestChanges = await checkGuests(team.id, playerIds, guests);
  if ("error" in guestChanges) return { error: guestChanges.error, status: 400 };

  const result = await saveHousehold({ teamId: team.id, guardians: input, playerIds });
  if (!result.ok) return { error: result.error, status: 400 };
  // Before any invite below, which takes its expiry from the last day
  for (const g of guestChanges.changes) await db.update(players).set({ guestUntil: g.guestUntil }).where(eq(players.id, g.id));

  // Only the owner gives or takes away staff roles
  const roleNotes: string[] = [];
  // Coach invites count toward "Save and invite": they're how that parent joins
  let sent = 0;
  let linkOnly = 0;
  const previous = (g: HouseholdGuardianInput) =>
    before?.guardians.find((b) => g.originalEmail && b.email === normalizeEmail(g.originalEmail));
  if (isOwner) {
    for (const g of input) {
      // Removed parents' coach invites were cancelled with their contacts
      if (g.remove) continue;
      if (g.role !== "parent" && !parseStaffRole(g.role)) continue;
      const was = previous(g);
      const email = normalizeEmail(g.email);
      const change = await setGuardianRole({
        request,
        team,
        guardian: {
          email,
          name: g.name,
          userId: was?.userId ?? null,
          staffRole: was?.staffRole ?? null,
          // A new email cancelled the old address's coach invite
          staffInvite: was && was.email === email ? was.staffInvite : null,
        },
        role: parseStaffRole(g.role),
        owner: actor,
      });
      if (change) roleNotes.push(change.note);
      if (change?.invite === "sent") sent++;
      if (change?.invite === "link-only") linkOnly++;
    }
  }

  if (invite) {
    for (const g of input) {
      if (g.remove) continue;
      const email = normalizeEmail(g.email);
      const was = previous(g);
      const fresh =
        !was ||
        was.email !== email ||
        was.status === "not-invited" ||
        was.status === "expired" ||
        // Their coach invite was just cancelled, so they join as a parent instead
        (isOwner && !!was.staffInvite && g.role === "parent");
      // A parent just invited as a coach joins through that invite instead
      const coachInvite = isOwner && !was?.userId && parseStaffRole(g.role);
      if (!fresh || coachInvite) continue;
      const outcome = await inviteFamily({ request, teamId: team.id, email, invitedBy: actor });
      if (outcome.result === "sent") sent++;
      if (outcome.result === "link-only") linkOnly++;
    }
  }

  return {
    emails: input.filter((g) => !g.remove).map((g) => normalizeEmail(g.email)),
    roleNotes,
    invited: invite ? { sent, linkOnly } : null,
  };
}

// The guest choices shown for the household's players, checked like the
// player form's, and only the ones that change
type GuestChanges = { changes: { id: string; guestUntil: string | null }[] } | { error: string };

async function checkGuests(teamId: string, playerIds: string[], guests: GuestChoice[]): Promise<GuestChanges> {
  const picked = new Set(playerIds);
  const shown = guests.filter((g) => picked.has(g.playerId));
  if (shown.length === 0) return { changes: [] };
  const current = await db
    .select({ id: players.id, name: players.name, guestUntil: players.guestUntil })
    .from(players)
    .where(and(eq(players.teamId, teamId), inArray(players.id, shown.map((g) => g.playerId))));
  const today = todayISO();
  const changes: { id: string; guestUntil: string | null }[] = [];
  for (const p of current) {
    const choice = shown.find((g) => g.playerId === p.id)!;
    const parsed = parseGuestForm({ guest: choice.guest, lastDay: choice.lastDay }, today, p.guestUntil);
    if ("error" in parsed) return { error: `${p.name}: ${parsed.error}` };
    if (parsed.guestUntil !== p.guestUntil) changes.push({ id: p.id, guestUntil: parsed.guestUntil });
  }
  return { changes };
}

/** Removes every parent or guardian of a household from the team (their kids stay) */
export async function deleteHousehold(teamId: string, emails: string[]) {
  for (const email of emails) await deleteFamily(teamId, email);
}

// ---------------------------------------------------------------------------
// The apps' JSON (families-json.ts), loaded here

/** GET /api/v1/teams/:teamId/families */
export async function familiesApiJson(request: Request, team: Team, isOwner: boolean) {
  const { families, missing, toInvite } = await familiesView(request, team, isOwner);
  return familiesJson({
    families: families.map((f) => ({ ...f, key: familyKey(team.id, f.email) })),
    missing,
    kind: team.kind,
    isOwner,
    toInvite,
    emailConfigured: isEmailConfigured(),
    today: todayISO(),
  });
}

/** One family's page (the web's family panel), or null when the email isn't a family on the team */
export async function familyDetailApiJson(request: Request, team: Team, isOwner: boolean, email: string) {
  const { families } = await familiesView(request, team, isOwner);
  const family = findFamily(families, { email });
  if (!family) return null;
  const context = await getFamilyContext(team.id, family);
  return familyDetailJson({
    ...context,
    // The owner shares a coach invite's link too, as on the list
    inviteUrl: family.inviteUrl,
    notesCount: context.notes.length,
    key: familyKey(team.id, family.email),
    invite: inviteAction(family, isOwner),
    kind: team.kind,
  });
}

/** Add family (no email, optionally starting with `playerId` picked) or Edit family, as the web's page loads it */
export async function householdApiJson(team: Team, isOwner: boolean, opts: { email: string | null; playerId: string | null }) {
  const roster = await db
    .select({ id: players.id, name: players.name, guestUntil: players.guestUntil })
    .from(players)
    .where(and(eq(players.teamId, team.id), currentPlayer()))
    .orderBy(players.name);
  const household = opts.email ? await getHousehold(team.id, opts.email, team.coachId) : null;
  if (opts.email && !household) return null;
  const today = todayISO();
  return householdFormJson({
    household,
    preselect: !household && opts.playerId && roster.some((p) => p.id === opts.playerId) ? [opts.playerId] : [],
    roster,
    isOwner,
    suggestedGuestUntil: defaultGuestUntil(today),
    today,
  });
}

/** Every email in the household `email` belongs to, for Remove family; null when it isn't one */
export async function householdEmails(teamId: string, coachId: string, email: string) {
  const household = await getHousehold(teamId, email, coachId);
  return household ? household.guardians.map((g) => g.email) : null;
}

import { STAFF_ROLES, staffRoleLabel, type StaffRole } from "./team-roles.ts";
import { teamWords, type TeamKind } from "./team-words.ts";
import { familyCutoff, guestLabel } from "./guests.ts";
import { groupHouseholds, householdOnApp } from "./households.ts";

// The apps' Families screen, family page and Edit family (roster.families),
// shaped like the web's team.families.tsx and team.families.edit.tsx. Pure,
// so the words and rules are unit tested; families.server.ts loads the rows.

export type FamilyStatus = "joined" | "invited" | "expired" | "not-invited";
export type Tone = "success" | "primary" | "warning" | "danger" | "neutral";

// Families still waiting for a first (or fresh) invite. A parent invited as
// staff gets their coach invite again, which only the owner can send.
export const needsInvite = (f: { status: FamilyStatus; staffInvite: unknown }, isOwner: boolean) =>
  (f.status === "not-invited" || f.status === "expired") && (!f.staffInvite || isOwner);

/** What an invite (one family, or Invite all) did, in the web's words */
export function inviteSummary(outcomes: { result: "sent" | "link-only" | "linked" | "no-players"; linkedCount?: number }[]) {
  const sent = outcomes.filter((o) => o.result === "sent").length;
  const linkOnly = outcomes.filter((o) => o.result === "link-only").length;
  const linked = outcomes.filter((o) => o.result === "linked");
  const parts: string[] = [];
  if (sent) parts.push(`Emailed ${sent} ${sent === 1 ? "invite" : "invites"}.`);
  if (linkOnly) parts.push(`${linkOnly} ${linkOnly === 1 ? "invite is" : "invites are"} ready: copy the link${linkOnly === 1 ? "" : "s"} below and send ${linkOnly === 1 ? "it" : "them"} yourself.`);
  if (linked.length) parts.push(`Linked ${linked.reduce((n, o) => n + (o.linkedCount ?? 0), 0)} more ${linked.length === 1 ? "player" : "players"} to families already on the app.`);
  return parts.join(" ") || "Nothing to do.";
}

export type FamilyRowInput = {
  email: string;
  parentNames: string[];
  kids: { id: string; name: string; linked: boolean; reached: boolean; guestUntil: string | null }[];
  status: FamilyStatus;
  invitedAt: string | null;
  inviteUrl: string | null;
  staffInvite: StaffRole | null;
  account: { userId: string; staffRole: StaffRole | null; isOwner: boolean } | null;
  /** The key that starts this staff member's private thread with them (POST /teams/:teamId/conversations) */
  key: string;
};

export const statusBadge: Record<FamilyStatus, { text: string; tone: Tone }> = {
  joined: { text: "On the app", tone: "success" },
  invited: { text: "Invited", tone: "primary" },
  expired: { text: "Invite expired", tone: "warning" },
  "not-invited": { text: "Not invited", tone: "neutral" },
};

const firstName = (name: string) => name.trim().split(/\s+/)[0] || name;

/** The roles the owner can pick for someone on the app: a parent (or player), then each staff role */
export function roleChoices(kind: TeamKind, { includeParent = true } = {}) {
  return [
    ...(includeParent ? [{ value: "parent", label: kind === "adult" ? "Player" : "Parent" }] : []),
    ...STAFF_ROLES.map((r) => ({ value: r as string, label: staffRoleLabel(r) })),
  ];
}

/** What the invite button on a parent's line says, or null when there's nothing to send */
export function inviteAction(f: Pick<FamilyRowInput, "status" | "kids" | "staffInvite">, isOwner: boolean) {
  const unlinked = f.kids.some((k) => !k.linked);
  if (f.status === "joined" && !unlinked) return null;
  // A coach invite is the owner's to send again
  if (f.staffInvite && !isOwner) return null;
  const label =
    f.status === "joined" ? "Link new kids" : f.status === "not-invited" ? "Invite" : f.status === "expired" ? "Send new link" : "Resend";
  return { label, primary: f.status === "not-invited" };
}

export function parentJson(f: FamilyRowInput, isOwner: boolean, kind: TeamKind) {
  const unlinked = f.status === "joined" ? f.kids.filter((k) => !k.linked).map((k) => firstName(k.name)) : [];
  const staffRole = f.account?.staffRole ?? null;
  const pendingStaff = f.staffInvite && f.status !== "joined" ? f.staffInvite : null;
  return {
    email: f.email,
    names: f.parentNames.join(", ") || f.email,
    key: f.key,
    status: f.status,
    badge: statusBadge[f.status],
    staffRole: staffRole ? { value: staffRole, label: staffRoleLabel(staffRole) } : null,
    staffInvite: pendingStaff ? { value: pendingStaff, label: staffRoleLabel(pendingStaff) } : null,
    invitedAt: f.status === "invited" ? f.invitedAt : null,
    note:
      f.status === "invited"
        ? `${f.staffInvite ? "Coach invite sent" : "Invited"}. Resend makes a new link and stops this one.`
        : f.status === "expired"
          ? `The link has expired. Send a new one to ${f.staffInvite ? "bring them in as a staff member" : "invite them"}.`
          : unlinked.length
            ? `Not linked yet: ${unlinked.join(", ")}`
            : null,
    noteTone: (f.status === "expired" || unlinked.length ? "warning" : "neutral") as Tone,
    invite: inviteAction(f, isOwner),
    inviteUrl: f.inviteUrl,
    // The owner sets a team role once they're on the app; the owner's own account can't stop being staff
    role:
      isOwner && f.account
        ? { current: staffRole ?? "parent", choices: roleChoices(kind, { includeParent: !f.account.isOwner }) }
        : null,
  };
}

export type FamiliesInput = {
  families: FamilyRowInput[];
  missing: { id: string; name: string }[];
  kind: TeamKind;
  isOwner: boolean;
  toInvite: number;
  emailConfigured: boolean;
  today: string;
};

export function familiesJson(v: FamiliesInput) {
  const w = teamWords(v.kind);
  const adult = v.kind === "adult";
  const households = groupHouseholds(v.families);
  const joined = households.filter(householdOnApp).length;
  return {
    adult,
    isOwner: v.isOwner,
    households: households.map((parents) => ({
      // The first parent's email opens the family's page and Edit family
      email: parents[0].email,
      name: parents[0].kids.map((k) => k.name).join(" & "),
      players: parents[0].kids.map((k) => ({ id: k.id, name: k.name })),
      guestLabel: guestLabel(familyCutoff(parents[0].kids.map((k) => k.guestUntil)), v.today),
      parents: parents.map((f) => parentJson(f, v.isOwner, v.kind)),
    })),
    missing: v.missing,
    inviteAll:
      v.toInvite > 0
        ? {
            count: v.toInvite,
            label: `Invite ${v.toInvite} ${adult ? (v.toInvite === 1 ? "player" : "players") : v.toInvite === 1 ? "parent" : "parents"}`,
          }
        : null,
    words: {
      title: w.Families,
      add: `Add ${w.family}`,
      summary: adult
        ? `${joined} of ${households.length} players are on the app. Players RSVP to games and practices and get team messages.`
        : `${joined} of ${households.length} families are on the app. Parents RSVP their kids to games and practices and get team messages.`,
      noEmail: v.emailConfigured ? null : `Email isn't set up on this server, so invites aren't emailed. Share each ${w.family}'s link with them.`,
      empty: adult ? "Add each player's own email on Edit player, then invite them here." : "Add a parent with an email for each player, then invite them here.",
      emptyTitle: adult ? "No player emails yet" : "No family emails yet",
      missingTitle: adult ? "No email" : "No family email",
      missingHint: adult ? "Add their email to invite them." : "Add a family with an email to invite them.",
    },
  };
}

// ---------------------------------------------------------------------------
// One family's page: the web's family panel (FamilyContext)

export type Reach = "push" | "app" | "email";
export type RsvpStatus = "yes" | "no" | "maybe";
export type AnnouncementState = "failed" | "bounced" | "replied" | "acknowledged" | "opened" | "delivered" | "sent" | "pending";

const reachText: Record<Reach, string> = {
  push: "Gets a notification for your messages",
  app: "On the app, notifications off, so replies are emailed too",
  email: "Not on the app, so your messages go by email",
};

const rsvp: Record<RsvpStatus, { text: string; tone: Tone }> = {
  yes: { text: "Going", tone: "success" },
  maybe: { text: "Maybe", tone: "warning" },
  no: { text: "Can't go", tone: "danger" },
};

export const announcementBadge: Record<AnnouncementState, { text: string; tone: Tone }> = {
  acknowledged: { text: "Got it", tone: "success" },
  replied: { text: "Replied", tone: "success" },
  opened: { text: "Opened", tone: "primary" },
  delivered: { text: "Delivered", tone: "neutral" },
  sent: { text: "Sent", tone: "neutral" },
  pending: { text: "Sending", tone: "neutral" },
  bounced: { text: "Bounced", tone: "danger" },
  failed: { text: "Didn't send", tone: "danger" },
};

export type FamilyDetailInput = {
  email: string;
  label: string;
  parentNames: string[];
  kids: { id: string; name: string; linked: boolean }[];
  status: FamilyStatus;
  inviteUrl: string | null;
  reach: Reach;
  upcoming: { key: string; type: "game" | "practice"; id: string; title: string; date: string; time: string | null; answers: { playerId: string; name: string; status: RsvpStatus | null }[] }[];
  announcements: { id: string; subject: string; createdAt: string; state: AnnouncementState }[];
  notesEmail: string;
  notesCount: number;
  key: string;
  invite: { label: string; primary: boolean } | null;
  kind: TeamKind;
};

export function familyDetailJson(f: FamilyDetailInput) {
  const w = teamWords(f.kind);
  return {
    email: f.email,
    label: f.label,
    key: f.key,
    // On an adult team the player is the contact, so their name is already the label
    parentNames: f.kind === "adult" ? null : f.parentNames.join(", ") || "No name on file",
    players: f.kids.map((k) => ({ id: k.id, name: k.name, notLinked: f.status === "joined" && !k.linked })),
    badge: statusBadge[f.status],
    reach: reachText[f.reach],
    invite: f.invite,
    inviteUrl: f.inviteUrl,
    upcoming: f.upcoming.map((e) => ({
      key: e.key,
      type: e.type,
      id: e.id,
      title: e.title,
      date: e.date,
      time: e.time,
      answers: e.answers.map((a) => ({
        playerId: a.playerId,
        text: `${e.answers.length > 1 ? `${a.name}: ` : ""}${a.status ? rsvp[a.status].text : "No answer"}`,
        tone: a.status ? rsvp[a.status].tone : ("neutral" as Tone),
      })),
    })),
    announcements: f.announcements.map((a) => ({ id: a.id, subject: a.subject, createdAt: a.createdAt, badge: announcementBadge[a.state] })),
    notes: { email: f.notesEmail, count: f.notesCount },
    words: {
      family: w.Family,
      upcoming: "Next two weeks",
      noUpcoming: "Nothing on the schedule.",
      noAnnouncements: `None sent to this ${w.family} yet.`,
    },
  };
}

// ---------------------------------------------------------------------------
// Edit family (youth teams): every parent or guardian of the same kids

export type HouseholdInput = {
  guardians: {
    email: string;
    name: string;
    phone: string;
    status: FamilyStatus;
    userId: string | null;
    staffRole: StaffRole | null;
    isTeamOwner: boolean;
    staffInvite: StaffRole | null;
  }[];
  playerIds: string[];
  related: { email: string; name: string }[];
} | null;

export type HouseholdFormInput = {
  household: HouseholdInput;
  preselect: string[];
  roster: { id: string; name: string; guestUntil: string | null }[];
  isOwner: boolean;
  suggestedGuestUntil: string;
  today: string;
};

/** A guardian's role on the form: their staff role on the app, a pending coach invite's, or parent */
export function guardianRole(g: { userId: string | null; staffRole: StaffRole | null; staffInvite: StaffRole | null }) {
  return (g.userId ? g.staffRole : g.staffInvite) ?? "parent";
}

/** What picking `role` on a guardian's card means, against the role they have now (`current`). `g` is null for a new one. */
export function roleHint(g: { userId: string | null; isTeamOwner: boolean } | null, onApp: boolean, role: string, current: string) {
  if (g?.isTeamOwner) return "You own this team, so you're always on the staff.";
  const label = role === "parent" ? null : staffRoleLabel(role as StaffRole).toLowerCase();
  if (role === current) {
    if (!label) return "Parents see their kids' schedule, messages and the team feed. Staff also get the coach view.";
    if (g?.userId) return `Has the coach view as ${label}, and is still a parent to these players.`;
    return `Invited to join the staff as ${label}. They'll be linked to these players when they accept.`;
  }
  if (!label) {
    return g?.userId ? "Saving takes away their coach access. They stay a parent." : "Saving cancels their coach invite.";
  }
  if (onApp && g?.userId) return `Saving gives them the coach view as ${label}.`;
  return `Saving emails them an invite to join the staff as ${label}. Accepting it also links them to these players.`;
}

const roleHints = (g: { userId: string | null; isTeamOwner: boolean } | null, onApp: boolean, current: string) =>
  Object.fromEntries(roleChoices("youth").map((c) => [c.value, roleHint(g, onApp, c.value, current)]));

export function householdFormJson(v: HouseholdFormInput) {
  const h = v.household;
  return {
    isNew: !h,
    isOwner: v.isOwner,
    guardians: (h?.guardians ?? []).map((g) => {
      const role = guardianRole(g);
      const onApp = g.status === "joined";
      return {
        originalEmail: g.email,
        name: g.name,
        email: g.email,
        phone: g.phone,
        badge: statusBadge[g.status],
        onApp,
        role,
        // The team's owner is always on the staff
        roleLocked: g.isTeamOwner,
        roleHints: roleHints(g, onApp, role),
        // Save and invite has someone to invite: not invited, expired, or a coach invite taken back (role "parent")
        needsInvite: g.status === "not-invited" || g.status === "expired",
        staffInvitePending: !g.userId && !!g.staffInvite,
      };
    }),
    // A new parent or guardian's card
    newGuardianRoleHints: roleHints(null, false, "parent"),
    playerIds: h ? h.playerIds : v.preselect,
    related: h?.related ?? [],
    roster: v.roster.map((p) => ({ id: p.id, name: p.name, guestUntil: p.guestUntil, guestLabel: guestLabel(p.guestUntil, v.today) })),
    roles: roleChoices("youth"),
    suggestedGuestUntil: v.suggestedGuestUntil,
    today: v.today,
    words: {
      title: h ? "Edit family" : "Add family",
      description: "Add each parent or guardian with their own email. They each get an invite and see every player you pick here.",
      save: h ? "Save" : "Add family",
      saveInvite: h ? "Save and invite" : "Add and invite",
      onAppEmail: "Already on the app. Changing the email doesn't sign them out or remove their access; send a new invite if they'll use the new address.",
      playersHint: h
        ? "Applies to every parent and guardian above. Unchecking a player also removes their access to that player in the app."
        : "Every parent and guardian above sees these players.",
      related: "Also a parent of some of these players, edited separately:",
      deleteHint: h
        ? `Deletes ${h.guardians.map((g) => g.email).join(" and ")} from this team's contacts, cancels any pending invites, and removes their access to these players in the app. Past messages stay. To remove just one parent, use Remove on their card above.`
        : null,
    },
  };
}

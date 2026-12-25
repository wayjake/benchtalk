// A team's Settings as the apps get them (GET /api/v1/teams/:teamId/settings),
// with the same sentences as the web's page (team.settings.tsx). Pure: tested
// in team-settings-json.test.ts.

import { ARRIVE_CHOICES, arriveLabel } from "./arrival.ts";
import { STAFF_ROLES, staffRoleLabel, type StaffRole } from "./team-roles.ts";
import { TEAM_KIND_CHOICES, ageGroupLabel, type TeamKind } from "./team-words.ts";

type Words = { family: string; families: string; Families: string; parent: string };

export type SettingsIn = {
  team: {
    name: string;
    kind: TeamKind;
    format: string;
    ageGroup: string | null;
    season: string | null;
    region: string | null;
    teamNumber: string | null;
    gameArriveMinutes: number | null;
    practiceArriveMinutes: number | null;
    archivedAt: string | null;
  };
  role: "owner" | "coach";
  staff: { userId: string; name: string | null; email: string; role: StaffRole; isOwner: boolean }[];
  pendingInvites: { id: string; email: string | null; role: StaffRole; url: string; expiresAt: string }[];
  playerCount: number;
  emailConfigured: boolean;
};

export type InviteMade = { email: string; url: string; role: StaffRole; teamNames: string[]; skippedTeams: string[]; emailed: boolean };

/** "Dec 28" in the app's time zone, so every device says the same */
export function shortDate(iso: string, timeZone: string) {
  return new Intl.DateTimeFormat("en-US", { month: "short", day: "numeric", timeZone }).format(new Date(iso));
}

/** Arrival choices: none, the usual ones, and a stored value that isn't one of them */
export function arriveChoices(...stored: (number | null)[]) {
  const minutes = [...new Set([...ARRIVE_CHOICES, ...stored.filter((n): n is number => !!n)])].sort((a, b) => a - b);
  return [{ minutes: null as number | null, label: "No arrival time" }, ...minutes.map((n) => ({ minutes: n as number | null, label: arriveLabel(n) }))];
}

export const ROLE_OPTIONS = STAFF_ROLES.map((id) => ({ id, label: staffRoleLabel(id) }));

export function teamSettingsJson(s: SettingsIn, meId: string, words: Words, timeZone: string, webPath: string) {
  const owner = s.role === "owner";
  const adult = s.team.kind === "adult";
  const archived = Boolean(s.team.archivedAt);
  const kindLocked = s.playerCount > 0;
  return {
    isOwner: owner,
    details: {
      name: s.team.name,
      ageGroup: s.team.ageGroup,
      ageGroupLabel: ageGroupLabel(s.team.kind),
      // The web form's examples
      placeholders: { ageGroup: adult ? "Over 30, Div 2" : "BU14", season: "Fall 2026", region: "254", teamNumber: "4" },
      season: s.team.season,
      region: s.team.region,
      teamNumber: s.team.teamNumber,
      // Adult teams don't have a region or team number
      league: !adult,
      format: s.team.format,
      hint: "These fill in the top of your game cards.",
    },
    arrival: {
      gameMinutes: s.team.gameArriveMinutes,
      practiceMinutes: s.team.practiceArriveMinutes,
      choices: arriveChoices(s.team.gameArriveMinutes, s.team.practiceArriveMinutes),
      intro: `How early ${words.families} should get there. They see "Arrive by" on their schedule, and synced calendars get an Arrive event before the game or practice.`,
      hint: "Applies to every game or practice left on Team default, including ones already scheduled. One you gave its own arrival time (or none) keeps it.",
    },
    kind: {
      current: s.team.kind,
      choices: TEAM_KIND_CHOICES.map((c) => ({ id: c.kind, label: c.label, hint: c.hint })),
      canChange: owner && !kindLocked,
      note: kindLocked
        ? "Switching a team that has players between youth and adult is coming."
        : owner
          ? "You can change this until you add players."
          : "Only the team owner can change this.",
    },
    staff: {
      intro: `Coaches, assistant coaches, and team managers can all plan lineups, manage the roster, edit games, and message ${words.families}.`,
      members: s.staff.map((m) => ({
        userId: m.userId,
        name: m.name || m.email,
        email: m.name ? m.email : null,
        role: m.role,
        roleLabel: staffRoleLabel(m.role),
        isOwner: m.isOwner,
        isMe: m.userId === meId,
        // The owner changes everyone's role but their own stays put here, like the web
        canChange: owner && !m.isOwner,
      })),
      ownerNote: "Created the team. Only the owner can invite, remove, or change roles.",
      roles: ROLE_OPTIONS,
    },
    // Only the owner sees invites and can make one
    invites: owner
      ? s.pendingInvites.map((i) => ({
          id: i.id,
          email: i.email,
          role: i.role,
          roleLabel: staffRoleLabel(i.role),
          url: i.url,
          expires: `Expires ${shortDate(i.expiresAt, timeZone)}`,
        }))
      : [],
    invite: owner
      ? {
          intro: `They'll be able to plan lineups, manage the roster, and edit games on this team. Only you can invite or remove staff. To give a ${words.parent} who's already on the app a role, use ${words.Families}.`,
          emailConfigured: s.emailConfigured,
        }
      : null,
    archive: {
      archived,
      title: archived ? "This team is archived" : "Archive this team",
      text: archived
        ? "It's hidden from the team switcher and your team list for everyone on staff. Everything is still here, and it works as before."
        : "For a season that's over: the team drops out of the team switcher and your team list for everyone on staff. Nothing is deleted, and you can still open it from All teams > Archived teams, or bring it back.",
      canChange: owner,
      note: owner ? null : `Only the team's owner can ${archived ? "bring it back" : "archive it"}.`,
    },
    webPath,
  };
}

/** What the app shows after an invite: the web form's sentence, and the link when it wasn't emailed */
export function inviteMadeJson(invite: InviteMade, emailConfigured: boolean) {
  const teams = invite.teamNames.join(", ");
  return {
    email: invite.email,
    url: invite.url,
    emailed: invite.emailed,
    message: invite.emailed
      ? `Invite emailed to ${invite.email} for ${teams}.`
      : `Invite created for ${invite.email} (${teams}). ${emailConfigured ? "The email didn't send" : "Email isn't set up yet"}, so send them this link yourself:`,
  };
}

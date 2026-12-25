// A team's Settings, shared by the web (team.settings.tsx) and the apps
// (/api/v1/teams/:teamId/settings): its details, arrival times and kind, the
// team staff with their roles, staff invites, and archiving. Only the owner
// changes the kind, invites, changes roles, removes staff and archives.
// Actions throw SettingsError with a message to show.

import { and, count, desc, eq, sql } from "drizzle-orm";
import { db, players, teamInvites, teams } from "~/db";
import { getTeamStaff, removeFromStaff, setStaffRole, type TeamRole } from "~/utils/team-access.server";
import { inviteUrl } from "~/utils/invites.server";
import { inviteStaff, setTeamArchived, type StaffInviteResult } from "~/utils/staff-invites.server";
import { isEmailConfigured } from "~/utils/email.server";
import { parseStaffRole, staffRoleLabel, type StaffRole } from "~/utils/team-roles";
import { readTeamArrive } from "~/utils/arrival";
import { parseTeamKind, teamWords } from "~/utils/team-words";
import { parseId } from "~/utils/ids";
import type { FormLike } from "~/utils/ledger-forms.server";

type Team = typeof teams.$inferSelect;
type Access = { team: Team; role: TeamRole };
type Sender = Parameters<typeof inviteStaff>[0]["user"];

export class SettingsError extends Error {
  constructor(
    message: string,
    readonly status = 400
  ) {
    super(message);
  }
}

export async function teamSettings({ team, role }: Access, request: Request) {
  const staff = await getTeamStaff(team.id);
  // A team's kind can change here only while it has no players; switching one
  // with players is Phase 3 of docs/roadmap.md
  const [{ playerCount }] = await db.select({ playerCount: count() }).from(players).where(eq(players.teamId, team.id));

  let pendingInvites: { id: string; email: string | null; role: StaffRole; url: string; expiresAt: string }[] = [];
  if (role === "owner") {
    const invites = await db
      .select()
      .from(teamInvites)
      .where(and(eq(teamInvites.teamId, team.id), eq(teamInvites.status, "pending")))
      .orderBy(desc(teamInvites.createdAt));
    pendingInvites = invites
      .filter((invite) => invite.shareCode && new Date(invite.expiresAt).getTime() > Date.now())
      .map((invite) => ({
        id: invite.id,
        email: invite.email,
        role: invite.role,
        url: inviteUrl(request, invite.shareCode!),
        expiresAt: invite.expiresAt,
      }));
  }
  return { team, role, staff, pendingInvites, playerCount, emailConfigured: isEmailConfigured() };
}

export type TeamSettings = Awaited<ReturnType<typeof teamSettings>>;

export const SETTINGS_ACTIONS = ["updateTeam", "arriveDefaults", "setKind", "invite", "revokeInvite", "setRole", "removeMember", "archive", "unarchive"] as const;

function ownerOnly(role: TeamRole) {
  if (role !== "owner") throw new SettingsError("Only the team owner can do that", 403);
}

/** What it did: a sentence to show, or the invite made (its link, and whether it was emailed) */
export async function teamSettingsAction(
  { team, role }: Access,
  user: Sender,
  intent: string,
  form: FormLike,
  request: Request
): Promise<{ success: string } | { invite: StaffInviteResult }> {
  const text = (key: string) => String(form.get(key) ?? "").trim();
  switch (intent) {
    // Archiving hides the team from everyone's switcher and team list, so only the owner does it
    case "archive":
    case "unarchive": {
      ownerOnly(role);
      const archive = intent === "archive";
      await setTeamArchived(team.id, user.id, archive);
      return { success: archive ? "Archived. It's under All teams > Archived teams now." : "Back in your team list and switcher." };
    }
    case "setKind": {
      ownerOnly(role);
      const kind = parseTeamKind(form.get("kind"));
      if (!kind) throw new SettingsError("Pick a youth team or an adult team");
      const [{ playerCount }] = await db.select({ playerCount: count() }).from(players).where(eq(players.teamId, team.id));
      if (playerCount > 0) throw new SettingsError("This team has players, so it can't switch yet. Switching a team with players is coming.");
      await db.update(teams).set({ kind, updatedAt: sql`CURRENT_TIMESTAMP` }).where(eq(teams.id, team.id));
      return { success: kind === "adult" ? "It's an adult team now" : "It's a youth team now" };
    }
    case "updateTeam": {
      const name = text("name");
      if (!name) throw new SettingsError("Team name is required");
      // Adult teams don't show the league details, so a save leaves them as they are
      const league = team.kind === "adult" ? {} : { region: text("region") || null, teamNumber: text("teamNumber") || null };
      await db
        .update(teams)
        .set({ name, ageGroup: text("ageGroup") || null, season: text("season") || null, ...league, updatedAt: sql`CURRENT_TIMESTAMP` })
        .where(eq(teams.id, team.id));
      return { success: "Team details saved" };
    }
    // Only events following the default move; ones with their own arrival keep it
    case "arriveDefaults": {
      const game = readTeamArrive(form.get("gameArriveMinutes"));
      const practice = readTeamArrive(form.get("practiceArriveMinutes"));
      if (game === undefined || practice === undefined) throw new SettingsError("Pick when to arrive");
      await db
        .update(teams)
        .set({ gameArriveMinutes: game, practiceArriveMinutes: practice, updatedAt: sql`CURRENT_TIMESTAMP` })
        .where(eq(teams.id, team.id));
      return { success: "Arrival times saved" };
    }
    // This team only; inviting to several teams at once is on the Account page
    case "invite": {
      ownerOnly(role);
      const result = await inviteStaff({ request, user, email: text("email"), role: parseStaffRole(text("role")) ?? "coach", teamIds: [team.id] });
      if ("error" in result) throw new SettingsError(result.error);
      return { invite: result.invite };
    }
    case "revokeInvite": {
      ownerOnly(role);
      const inviteId = parseId(text("inviteId"));
      if (!inviteId) throw new SettingsError("That invite isn't there anymore");
      await db.update(teamInvites).set({ status: "revoked" }).where(and(eq(teamInvites.id, inviteId), eq(teamInvites.teamId, team.id)));
      return { success: "Invite revoked" };
    }
    case "setRole": {
      ownerOnly(role);
      const userId = parseId(text("userId"));
      const staffRole = parseStaffRole(text("role"));
      const member = (await getTeamStaff(team.id)).find((s) => s.userId === userId);
      if (!userId || !member || !staffRole) throw new SettingsError("That person isn't on the team staff");
      await setStaffRole(team.id, userId, staffRole, user.id);
      return { success: `${member.name || member.email} is now ${staffRoleLabel(staffRole).toLowerCase()}` };
    }
    case "removeMember": {
      ownerOnly(role);
      const userId = parseId(text("userId"));
      const member = (await getTeamStaff(team.id)).find((s) => s.userId === userId);
      if (!userId || !member || member.isOwner) throw new SettingsError("That person isn't on the team staff");
      await removeFromStaff(team.id, userId);
      const w = teamWords(team.kind);
      return {
        success: `${member.name || member.email} was removed from the staff. If they're a ${w.parent} on the team, they still have the ${team.kind === "adult" ? "app" : "family app"}.`,
      };
    }
    default:
      throw new SettingsError("Unknown action");
  }
}

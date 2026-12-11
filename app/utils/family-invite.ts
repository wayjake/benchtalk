// Rules for accepting a family invite (/join/<code> on the web,
// /api/v1/invites/<code>/accept in the apps). Pure, unit tested.

/**
 * On an adult team a player signs in as themselves: only an account with the
 * invited email gets access (access-filters.server.ts), so an invite can't be
 * accepted into another account. A youth team's invite can: the kids are added
 * to whoever is signed in.
 */
export function wrongAccountForInvite(teamKind: string, inviteEmail: string, accountEmail: string) {
  return teamKind === "adult" && inviteEmail.trim().toLowerCase() !== accountEmail.trim().toLowerCase();
}

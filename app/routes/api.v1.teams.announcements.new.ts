import { apiRoute } from "~/utils/api.server";
import { familyLabel } from "~/utils/announcements.server";
import { listFamilies } from "~/utils/parent-invites.server";
import { coachFromAddress, isEmailConfigured, isFamilyDeliveryRedirected } from "~/utils/email.server";
import { composeJson } from "~/utils/announcement-json";
import { requireAnnouncer } from "~/utils/announcement-api.server";
import { teamKindOf } from "~/utils/team-words";

// GET /api/v1/teams/:teamId/announcements/new -> 200 { families, from, hasOwnAddress, emailConfigured, redirectedTo, words, asks, limits }
// What the compose form needs, as the web's: every family with an email on
// file (`onApp` once a parent has joined), who it's from, and whether email
// works here. `redirectedTo`, outside production, is where every family's
// copy goes instead (the sender). Staff only.
export const loader = apiRoute("teams.announcements.new", async ({ request, params, client }) => {
  const { user, team, words } = await requireAnnouncer(request, client, params.teamId);
  const families = (await listFamilies(null, team.id)).map((f) => ({
    email: f.email,
    label: familyLabel(f, teamKindOf(team.kind)),
    onApp: f.status === "joined",
  }));
  return Response.json(
    composeJson({
      families,
      from: coachFromAddress(user, team).header,
      hasOwnAddress: Boolean(user.sendingEmail),
      emailConfigured: isEmailConfigured(),
      redirectedTo: isFamilyDeliveryRedirected() ? user.email : null,
      words,
    })
  );
});

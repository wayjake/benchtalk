import { apiError, apiRoute } from "~/utils/api.server";
import { readTournamentBody, requireTournament } from "~/utils/schedule-edit-api.server";
import { tournamentMovedNote, tournamentPageJson } from "~/utils/schedule-forms";
import { readTournamentForm } from "~/utils/tournaments";
import { deleteTournament, getTournament, getTournamentFiles, tournamentGames, updateTournament } from "~/utils/tournaments.server";
import type { Team, Tournament } from "~/db";

// GET    /api/v1/teams/:teamId/tournaments/:tournamentId -> 200 { tournament, games, files, limits, webPath }
// PATCH  /api/v1/teams/:teamId/tournaments/:tournamentId { name, startDate, endDate?, location?, notes? }
//        -> 200 { note, ...the page }: `note` says when games left it because they're not on its days any more
// DELETE /api/v1/teams/:teamId/tournaments/:tournamentId -> 200 { deleted: true }: its games stay, ungrouped
// A tournament's page, as the web's. `files` is how many are attached; they're
// on the web page (webPath). 404 when it isn't this team's.
async function page(team: Team, t: Tournament) {
  return tournamentPageJson({
    teamCode: team.code,
    tournament: t,
    games: await tournamentGames(t.id),
    files: (await getTournamentFiles(team.id, t.id)).length,
  });
}

export const loader = apiRoute("teams.tournament", async (ctx) => {
  const { team, tournament } = await requireTournament(ctx);
  return Response.json(await page(team, tournament));
});

export const action = apiRoute("teams.tournament.change", async (ctx) => {
  const { request } = ctx;
  if (request.method === "DELETE") {
    const { tournament } = await requireTournament(ctx);
    await deleteTournament(tournament);
    return Response.json({ deleted: true });
  }
  if (request.method !== "PATCH") return apiError(405, "method_not_allowed", "Use PATCH or DELETE.");
  const { team, tournament } = await requireTournament(ctx);
  const parsed = readTournamentForm(await readTournamentBody(request));
  if ("error" in parsed) return apiError(400, "bad_request", parsed.error);
  const moved = await updateTournament(tournament, parsed.values);
  return Response.json({ note: tournamentMovedNote(moved), ...(await page(team, (await getTournament(team.id, tournament.id))!)) });
});

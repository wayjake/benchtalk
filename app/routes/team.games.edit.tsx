import type { Route } from "./+types/team.games.edit";
import { Form, Link, data, redirect } from "react-router";
import { getUser } from "~/utils/auth.server";
import { requireTeamAccess } from "~/utils/team-access.server";
import { GameFormFields } from "~/components/GameFormFields";
import { findGame, notifyReach, updateGame } from "~/utils/schedule-edit.server";
import { gameNotesText } from "~/utils/game-notes";
import { NotifyChangeBox } from "~/components/NotifyChangeBox";
import { Alert, Card, Page, PageHeader, buttonClass } from "~/components/ui";
import { teamIdFromCode } from "~/utils/team-access.server";
import { parseId } from "~/utils/ids";
import { teamPath } from "~/utils/team-path";
import { tournamentChoices } from "~/utils/tournaments.server";
import { todayISO } from "~/utils/dates";

async function loadGame(request: Request, params: Route.LoaderArgs["params"]) {
  const user = await getUser(request);
  const teamId = await teamIdFromCode(params.teamCode);
  const { team } = await requireTeamAccess(teamId, user.id);
  const game = await findGame(teamId, parseId(params.gameId));
  if (!game) throw new Response("Game not found", { status: 404 });
  return { user, team, game };
}

export async function loader({ request, params }: Route.LoaderArgs) {
  const { team, game } = await loadGame(request, params);
  return data({
    team,
    game,
    notesText: gameNotesText(game.notes),
    tournaments: await tournamentChoices(team.id, todayISO(), game.tournamentId),
    // Who a change notification would reach: parents on the app with notifications on
    reach: await notifyReach(team.id),
  });
}

export async function action({ request, params }: Route.ActionArgs) {
  const { user, team, game } = await loadGame(request, params);
  const result = await updateGame(team, user, game, await request.formData());
  if ("error" in result) return data({ error: result.error }, { status: 400 });
  return redirect(`${teamPath(team)}/games`);
}

export function meta({}: Route.MetaArgs) {
  return [
    { title: "Edit game - BenchTalk" },
    { name: "description", content: "Edit a scheduled game" },
  ];
}

export default function EditGame({ loaderData, actionData }: Route.ComponentProps) {
  const { team, game, notesText, tournaments, reach } = loaderData;
  const error = actionData?.error;
  const gamesUrl = `${teamPath(team)}/games`;

  return (
    <Page width="narrow">
      <PageHeader back={{ to: gamesUrl, label: "Schedule" }} title="Edit game" description={`vs ${game.opponent}`} />

      {error && <Alert className="mb-6">{error}</Alert>}

      <Card>
        <Form method="post" className="space-y-6 p-5 sm:p-6">
          <GameFormFields
            tournaments={tournaments}
            arriveDefault={team.gameArriveMinutes}
            defaults={{
              tournamentId: game.tournamentId,
              opponent: game.opponent,
              gameDate: game.gameDate,
              gameTime: game.gameTime,
              field: game.field,
              homeAway: game.homeAway,
              notesText,
              familyNotes: game.familyNotes,
              arriveMinutes: game.arriveMinutes,
            }}
          />

          {game.status !== "cancelled" && <NotifyChangeBox reach={reach} />}

          <div className="flex flex-col-reverse gap-3 border-t border-line pt-5 sm:flex-row sm:justify-end">
            <Link to={gamesUrl} className={buttonClass({ variant: "secondary", size: "lg" })}>
              Cancel
            </Link>
            <button type="submit" className={buttonClass({ size: "lg" })}>
              Save changes
            </button>
          </div>
        </Form>
      </Card>
    </Page>
  );
}

import { useTeamWords } from "~/hooks/useTeamWords";
import type { Route } from "./+types/team.games-new";
import { Form, Link, data, redirect } from "react-router";
import { getUser } from "~/utils/auth.server";
import { requireTeamAccess } from "~/utils/team-access.server";
import { GameFormFields } from "~/components/GameFormFields";
import { createGame } from "~/utils/schedule-edit.server";
import { Alert, Card, Page, PageHeader, buttonClass } from "~/components/ui";
import { CalendarCheck, Lightbulb } from "@phosphor-icons/react";
import { teamIdFromCode } from "~/utils/team-access.server";
import { teamPath } from "~/utils/team-path";
import { getTournament, tournamentChoices } from "~/utils/tournaments.server";
import { parseId } from "~/utils/ids";
import { todayISO } from "~/utils/dates";

export async function loader({ request, params }: Route.LoaderArgs) {
  const user = await getUser(request);
  const teamId = await teamIdFromCode(params.teamCode);
  const { team } = await requireTeamAccess(teamId, user.id);
  // Coming from a tournament's page: start in it, on its first day
  const picked = await getTournament(teamId, parseId(new URL(request.url).searchParams.get("tournament")));
  return data({
    team,
    tournaments: await tournamentChoices(teamId, todayISO()),
    picked: picked ? { id: picked.id, startDate: picked.startDate } : null,
  });
}

export async function action({ request, params }: Route.ActionArgs) {
  const user = await getUser(request);
  const teamId = await teamIdFromCode(params.teamCode);
  const { team } = await requireTeamAccess(teamId, user.id);
  const result = await createGame(team, await request.formData());
  if ("error" in result) return data({ error: result.error }, { status: 400 });
  // Plan the lineup next
  return redirect(`${teamPath(params.teamCode)}/games/${result.game.id}/lineup`);
}

export function meta({}: Route.MetaArgs) {
  return [
    { title: "Schedule game - BenchTalk" },
    { name: "description", content: "Schedule a new game for your team" },
  ];
}

export default function NewGame({ loaderData, actionData }: Route.ComponentProps) {
  const { team, tournaments, picked } = loaderData;
  const error = actionData?.error;
  const gamesUrl = `${teamPath(team)}/games`;
  const w = useTeamWords();

  return (
    <Page width="narrow">
      <PageHeader
        back={{ to: gamesUrl, label: "Schedule" }}
        title="Schedule game"
        description={`Add a ${team.format} game. You'll plan the lineup next.`}
      />

      {error && <Alert className="mb-6">{error}</Alert>}

      <Card>
        <Form method="post" className="space-y-6 p-5 sm:p-6">
          <GameFormFields
            tournaments={tournaments}
            arriveDefault={team.gameArriveMinutes}
            defaults={picked ? { tournamentId: picked.id, gameDate: picked.startDate } : {}}
          />

          {/* Form actions */}
          <div className="flex flex-col-reverse gap-3 border-t border-line pt-5 sm:flex-row sm:justify-end">
            <Link to={gamesUrl} className={buttonClass({ variant: "secondary", size: "lg" })}>
              Cancel
            </Link>
            <button type="submit" className={buttonClass({ size: "lg" })}>
              <CalendarCheck size={20} weight="bold" />
              Schedule game
            </button>
          </div>
        </Form>
      </Card>

      {/* Tips */}
      <aside className="mt-6 rounded-2xl bg-primary-soft p-5 text-primary-ink">
        <h2 className="flex items-center gap-2 text-sm font-semibold">
          <Lightbulb size={18} weight="fill" />
          Scheduling tips
        </h2>
        <ul className="mt-2 list-disc space-y-1 pl-5 text-sm marker:text-primary/60">
          <li>Schedule games as soon as you get the season calendar.</li>
          <li>Add the field so {w.parents} know where to go.</li>
          <li>Use notes for anything unusual, like tournaments or makeup games.</li>
          <li>You can plan lineups and rotations after scheduling the game.</li>
        </ul>
      </aside>
    </Page>
  );
}

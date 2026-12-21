import { z } from "zod";
import { db } from "~/db";
import { apiError, apiRoute, readBody, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { createTask } from "~/utils/tasks.core";
import { taskBoardApiJson, taskDetailApiJson } from "~/utils/staff-tasks.server";
import { parseIds } from "~/utils/ids";

// The web's Tasks page (tasks.staff), team.tasks.tsx.
//
// GET  /api/v1/teams/:teamId/tasks -> 200 { today, adult, toConfirm, tasks, families, players, words }
// POST /api/v1/teams/:teamId/tasks { title, details?, link?, dueDate?, perFamily, coachConfirms, everyone, playerIds? } -> 201 the task's page
//
// `tasks` are in due date order with how many are done, waiting for a coach
// and still open. `families` are players grouped by the parents they share,
// each player with a mark per task they're on (in `tasks` order), and a
// Message button per parent with something still open
// (POST /teams/:teamId/tasks/message). `players` is the roster, for picking
// who a new task is for. `everyone` also covers players added later; otherwise
// `playerIds` picks. A refusal is 400 with a message to show.
const Body = z.object({
  title: z.string().max(500),
  details: z.string().max(5000).nullable().optional(),
  link: z.string().max(2000).nullable().optional(),
  dueDate: z.string().max(20).nullable().optional(),
  perFamily: z.boolean().optional(),
  coachConfirms: z.boolean().optional(),
  everyone: z.boolean(),
  playerIds: z.array(z.string().max(40)).max(200).optional(),
});

export const loader = apiRoute("teams.tasks", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  return Response.json(await taskBoardApiJson(team));
});

export const action = apiRoute("teams.tasks.create", async ({ request, params, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  const b = await readBody(request, Body);
  const result = await createTask(db, {
    teamId: team.id,
    createdBy: user.id,
    input: {
      title: b.title,
      details: b.details ?? null,
      link: b.link ?? null,
      dueDate: b.dueDate ?? null,
      perFamily: team.kind === "adult" ? false : b.perFamily === true,
      coachConfirms: b.coachConfirms === true,
    },
    playerIds: b.everyone ? "all" : parseIds(b.playerIds ?? []),
  });
  if (!result.ok) return apiError(400, "bad_request", result.error);
  return Response.json(await taskDetailApiJson(team, result.task.id), { status: 201 });
});

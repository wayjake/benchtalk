import { z } from "zod";
import { db } from "~/db";
import { apiError, apiRoute, readBody, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { updateTask } from "~/utils/tasks.core";
import { removeTask, taskDetailApiJson } from "~/utils/staff-tasks.server";
import { parseId } from "~/utils/ids";

// One task's page (tasks.staff), the web's team.tasks.detail.tsx and Edit.
//
// GET    /api/v1/teams/:teamId/tasks/:taskId -> 200 { today, adult, task, summary, scope, perFamilyNote, filters, startFilter, rows, unassigned }
// PATCH  /api/v1/teams/:teamId/tasks/:taskId { title, details?, link?, dueDate?, perFamily, coachConfirms } -> 200 the page again
// DELETE /api/v1/teams/:teamId/tasks/:taskId -> 204, the task and everyone's checkmarks
//
// Each row is a player on it: their mark, who did it and when (`familyDone`,
// `coachDone`: { text, at }), and the coach's note, which never reaches a
// family. `unassigned` are players who could be added. 404 for a task not on
// the team. A refusal is 400 with a message to show.
const Body = z.object({
  title: z.string().max(500),
  details: z.string().max(5000).nullable().optional(),
  link: z.string().max(2000).nullable().optional(),
  dueDate: z.string().max(20).nullable().optional(),
  perFamily: z.boolean().optional(),
  coachConfirms: z.boolean().optional(),
});

async function staffTask(request: Request, client: Parameters<typeof requireApiUser>[1], params: { teamId?: string; taskId?: string }) {
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  const taskId = parseId(params.taskId);
  if (!taskId) throw apiError(404, "not_found", "That task isn't there anymore.");
  return { user, team, taskId };
}

export const loader = apiRoute("teams.tasks.task", async ({ request, params, client }) => {
  const { team, taskId } = await staffTask(request, client, params);
  const json = await taskDetailApiJson(team, taskId);
  if (!json) return apiError(404, "not_found", "That task isn't there anymore.");
  return Response.json(json);
});

export const action = apiRoute("teams.tasks.task.save", async ({ request, params, client }) => {
  const { team, taskId } = await staffTask(request, client, params);

  if (request.method === "DELETE") {
    if (!(await removeTask(team.id, taskId))) return apiError(404, "not_found", "That task isn't there anymore.");
    return new Response(null, { status: 204 });
  }
  if (request.method !== "PATCH") return apiError(405, "method_not_allowed", "Use PATCH or DELETE.");

  const b = await readBody(request, Body);
  const result = await updateTask(db, team.id, taskId, {
    title: b.title,
    details: b.details ?? null,
    link: b.link ?? null,
    dueDate: b.dueDate ?? null,
    perFamily: team.kind === "adult" ? false : b.perFamily === true,
    coachConfirms: b.coachConfirms === true,
  });
  if (!result.ok) return apiError(result.error === "Task not found" ? 404 : 400, result.error === "Task not found" ? "not_found" : "bad_request", result.error);
  return Response.json(await taskDetailApiJson(team, taskId));
});

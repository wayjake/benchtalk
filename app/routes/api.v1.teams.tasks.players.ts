import { z } from "zod";
import { apiError, apiRoute, postOnly, readBody, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { changeTaskPlayers, taskDetailApiJson } from "~/utils/staff-tasks.server";
import { parseId, parseIds } from "~/utils/ids";

// POST /api/v1/teams/:teamId/tasks/:taskId/players { change, playerIds, note? } -> 200 the task's page
// `change`: confirm, unconfirm (take back), assign (add to the task), unassign
// (take off it; a task for everyone becomes one for the players left) or note
// (the coach's note on one player, `note` empty to clear it). On a once per
// family task, confirming one kid confirms their siblings too, so the app
// shows the page it gets back rather than patching one row. 404 for a task
// not on the team.
const Body = z.object({
  change: z.enum(["confirm", "unconfirm", "assign", "unassign", "note"]),
  playerIds: z.array(z.string().max(40)).min(1).max(200),
  note: z.string().max(2000).nullable().optional(),
});

export const loader = postOnly("teams.tasks.players");

export const action = apiRoute("teams.tasks.players", async ({ request, params, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  const taskId = parseId(params.taskId);
  const b = await readBody(request, Body);
  const playerIds = parseIds(b.playerIds);
  if (playerIds.length === 0) return apiError(400, "bad_request", "Pick at least one player.");
  const found = taskId ? await changeTaskPlayers(team.id, user.id, taskId, b.change, playerIds, b.note ?? null) : false;
  const json = found && taskId ? await taskDetailApiJson(team, taskId) : null;
  if (!json) return apiError(404, "not_found", "That task isn't there anymore.");
  return Response.json(json);
});

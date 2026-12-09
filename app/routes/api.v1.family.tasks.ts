import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiUser } from "~/utils/api.server";
import { getKids } from "~/utils/family.server";
import { checkFamilyTask, familyTasks } from "~/utils/tasks.server";
import { familyTasksJson } from "~/utils/family-tasks";
import { todayISO } from "~/utils/dates";

// GET /api/v1/family/tasks: the family's To do, every team they have kids on,
// in due date order (open, waiting and done; the app splits them). Someone
// with no kids gets an empty list. The rules are the web To do tab's.
async function list(userId: string) {
  const kids = await getKids(userId);
  const tasks = await familyTasks(kids);
  return familyTasksJson({ tasks, today: todayISO(), kids });
}

export const loader = apiRoute("family.tasks", async ({ request, client }) => {
  const user = await requireApiUser(request, client);
  return Response.json(await list(user.id));
});

// PUT /api/v1/family/tasks { taskId, playerIds, done } -> 200, the list again.
// Checks a task off for those kids (or takes the family's check back), as the
// web's Done and Undo. playerIds are one row's, as the list gave them.
const Body = z.object({
  taskId: z.string().uuid(),
  playerIds: z.array(z.string().uuid()).min(1).max(50),
  done: z.boolean(),
});

export const action = apiRoute("family.tasks.set", async ({ request, client }) => {
  if (request.method !== "PUT") return apiError(405, "method_not_allowed", "Use PUT.");
  const user = await requireApiUser(request, client);
  const b = await readBody(request, Body);
  const result = await checkFamilyTask(user.id, await getKids(user.id), b);
  if ("error" in result) return apiError(400, "bad_request", result.error);
  return Response.json(await list(user.id));
});

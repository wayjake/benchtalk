import { apiError, apiRoute, requireApiUser } from "~/utils/api.server";
import { getKids } from "~/utils/family.server";
import { giveBackJob, jobForFamily } from "~/utils/family-schedule.server";
import { parseId } from "~/utils/ids";

// DELETE /api/v1/jobs/:jobId/spots/:signupId -> 200 { job }
// "Can't do it": the family gives back a spot they hold. Staff get a push.
export const loader = apiRoute("jobs.spot", async () => apiError(405, "method_not_allowed", "Use DELETE."), { allowOutdated: true });

export const action = apiRoute("jobs.spot.give-back", async ({ request, params, client }) => {
  if (request.method !== "DELETE") return apiError(405, "method_not_allowed", "Use DELETE.");
  const user = await requireApiUser(request, client);
  const jobId = parseId(params.jobId);
  const signupId = parseId(params.signupId);
  if (!jobId || !signupId) return apiError(404, "not_found", "No such spot.");
  const kids = await getKids(user.id);
  const result = await giveBackJob(user.id, kids, { signupId, jobId });
  if ("error" in result) return apiError(result.status, result.status === 404 ? "not_found" : "bad_request", result.error);
  return Response.json({ job: await jobForFamily(user.id, kids, jobId) });
});

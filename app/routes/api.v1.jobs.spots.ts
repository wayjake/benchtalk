import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiUser } from "~/utils/api.server";
import { getKids } from "~/utils/family.server";
import { jobForFamily, volunteerForJob } from "~/utils/family-schedule.server";
import { parseId } from "~/utils/ids";

// POST /api/v1/jobs/:jobId/spots { playerId? } -> 201 { job }
// "I'll do it": the family takes an open spot on a volunteer job. The spot is
// kept under playerId (one of their kids on that team), or their first kid
// there. 409 conflict when the last spot just went or the family already has one.
export const loader = apiRoute("jobs.spots", async () => apiError(405, "method_not_allowed", "Use POST."), { allowOutdated: true });

const Body = z.object({ playerId: z.string().uuid().nullish() }).nullish();

export const action = apiRoute("jobs.spots.take", async ({ request, params, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  const jobId = parseId(params.jobId);
  if (!jobId) return apiError(404, "not_found", "No such job.");
  const b = await readBody(request, Body);
  const kids = await getKids(user.id);
  const result = await volunteerForJob(user.id, kids, { jobId, playerId: b?.playerId ?? null });
  if ("error" in result) return apiError(result.status, result.status === 409 ? "conflict" : "bad_request", result.error);
  return Response.json({ job: await jobForFamily(user.id, kids, jobId) }, { status: 201 });
});

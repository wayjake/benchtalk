import { z } from "zod";
import { apiError, apiRoute, postOnly, readBody, requireApiUser } from "~/utils/api.server";
import { REPORT_REASONS, REPORT_TARGETS, reportDetails } from "~/utils/moderation";
import { reportContent } from "~/utils/moderation.server";

// POST /api/v1/reports { kind, targetId, reason, details?, teamId? } -> 201 { id }
// Reporting a message, post, comment or person (App Review 1.2, Google Play
// UGC policy). The team's staff get a push and a Reports list, and BenchTalk
// gets an email. 404 when the reporter can't see it, or reports themselves.
// After a report the app should offer to block the person too.
const Body = z.object({
  kind: z.enum(REPORT_TARGETS),
  targetId: z.string().uuid(),
  reason: z.enum(REPORT_REASONS),
  details: z.string().max(2000).optional(),
  teamId: z.string().uuid().optional(), // For a person: the team you both are on
});

export const loader = postOnly("reports");

export const action = apiRoute("reports", async ({ request, client }) => {
  const user = await requireApiUser(request, client);
  const b = await readBody(request, Body);
  const id = await reportContent({
    reporterId: user.id,
    kind: b.kind,
    targetId: b.targetId,
    reason: b.reason,
    details: reportDetails(b.details),
    teamId: b.teamId ?? null,
  });
  if (!id) return apiError(404, "not_found", "That can't be reported. It may have been deleted.");
  return Response.json({ id }, { status: 201 });
});

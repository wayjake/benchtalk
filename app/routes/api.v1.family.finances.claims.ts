import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiUser } from "~/utils/api.server";
import { getKids } from "~/utils/family.server";
import { familyMoneyWithInvoices, sendFamilyClaim } from "~/utils/family-money.server";
import { familyFinancesJson } from "~/utils/family-finances";
import { LedgerError, PAYMENT_METHODS } from "~/utils/ledger";
import { parseCents } from "~/utils/money";

// POST /api/v1/family/finances/claims { teamId, amount, method, note?, clientKey }
// -> 201, the finances as GET /family/finances returns them.
// "I sent a payment": nothing is posted until staff confirm it arrived, and
// staff get an alert. The kids it's for are worked out as on the web. A
// retry with the same clientKey makes one claim.
export const loader = apiRoute("family.finances.claims", async () => apiError(405, "method_not_allowed", "Use POST."), { allowOutdated: true });

const Body = z.object({
  teamId: z.string().uuid(),
  // Dollars as typed ("85" or "85.50"), read without floats like the web form
  amount: z.string().max(20),
  method: z.enum(PAYMENT_METHODS),
  // Kept to 300 characters by createClaim, so a long one is cut, not refused
  note: z.string().max(2000).nullish(),
  clientKey: z.string().trim().min(8).max(100),
});

export const action = apiRoute("family.finances.claims.send", async ({ request, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  const b = await readBody(request, Body);
  const kids = await getKids(user.id);
  const kidsOnTeam = kids.filter((k) => k.teamId === b.teamId);
  if (kidsOnTeam.length === 0) return apiError(404, "not_found", "No such team.");
  const cents = parseCents(b.amount);
  if (cents === null || cents <= 0) return apiError(400, "bad_request", "Enter how much you sent in dollars, like 85 or 85.50");
  try {
    await sendFamilyClaim(user, b.teamId, kidsOnTeam, { cents, method: b.method, note: b.note?.trim() || null, clientKey: b.clientKey });
  } catch (e) {
    if (e instanceof LedgerError) return apiError(400, "bad_request", e.message);
    throw e;
  }
  return Response.json(familyFinancesJson(await familyMoneyWithInvoices(user.id, kids)), { status: 201 });
});

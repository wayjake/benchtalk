import { apiError, apiRoute, requireApiUser } from "~/utils/api.server";
import { getKids } from "~/utils/family.server";
import { familyMoneyWithInvoices } from "~/utils/family-money.server";
import { familyFinancesJson } from "~/utils/family-finances";
import { withdrawClaim } from "~/utils/ledger.server";
import { parseId } from "~/utils/ids";

// DELETE /api/v1/family/finances/claims/:claimId -> 200, the finances again.
// Takes back "I sent a payment" while staff haven't confirmed it. Only the
// person who sent it; anyone else's id, or one already handled, changes nothing.
export const loader = apiRoute("family.finances.claim", async () => apiError(405, "method_not_allowed", "Use DELETE."), { allowOutdated: true });

export const action = apiRoute("family.finances.claim.withdraw", async ({ request, params, client }) => {
  if (request.method !== "DELETE") return apiError(405, "method_not_allowed", "Use DELETE.");
  const user = await requireApiUser(request, client);
  const claimId = parseId(params.claimId);
  if (!claimId) return apiError(404, "not_found", "No such payment.");
  await withdrawClaim(user.id, claimId);
  const kids = await getKids(user.id);
  return Response.json(familyFinancesJson(await familyMoneyWithInvoices(user.id, kids)));
});

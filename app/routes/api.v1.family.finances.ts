import { apiRoute, requireApiUser } from "~/utils/api.server";
import { getKids } from "~/utils/family.server";
import { familyMoneyWithInvoices } from "~/utils/family-money.server";
import { familyFinancesJson } from "~/utils/family-finances";

// GET /api/v1/family/finances: on every team the family has kids on, what
// they owe (or are owed back), how to pay, payments they said they sent,
// invoices, shares and history. The rules are the web's family Finances page;
// the shape and what never leaves are family-finances.ts. Someone with no
// kids gets an empty list.
export const loader = apiRoute("family.finances", async ({ request, client }) => {
  const user = await requireApiUser(request, client);
  const kids = await getKids(user.id);
  return Response.json(familyFinancesJson(await familyMoneyWithInvoices(user.id, kids)));
});

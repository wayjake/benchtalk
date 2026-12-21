import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { jsonForm } from "~/utils/finances-staff.server";
import { EXPENSE_ACTIONS, expenseAction, expensePage } from "~/utils/finances-expense.server";
import { expenseJson } from "~/utils/finances-expense-json";
import { FormError } from "~/utils/ledger-forms.server";
import { LedgerError } from "~/utils/ledger";
import { parseId } from "~/utils/ids";
import { teamWords } from "~/utils/team-words";
import { teamPath } from "~/utils/team-path";
import { todayISO } from "~/utils/dates";

// One expense (finances.expenses), team.money.item.tsx.
//
// GET  /api/v1/teams/:teamId/finances/expenses/:itemId -> 200 { name, figures, people, history,
//      settle, shares, payOut, contribute, refundReceived, refundFamilies, files, games, edit, ... }
// POST the same { action, ... } -> 200 { page }
//
// Actions, with the web form's field names:
// - edit { name, category, dueDate, details, refundable, refundableCents, total, rounding }
// - shares { share: [key], "weight:<key>", "amount:<key>" }: who shares it
// - settle { confirmPaidOut }, reopen, matchTotal
// - expense { cents, feeCents, paidBy: "cash" | "staff:<id>", method, occurredOn, memo, clientKey }: pay out
// - vendorRefund { cents, method, occurredOn, memo, clientKey }: refund received
// - contribute { cents, from: "cash" | "staff:<id>", payerName, method, occurredOn, memo, clientKey }
// - credit { member: [key], mode: "split" | "each", cents, memo, clientKey }: refund families
// - games { gameId: [...] }, deleteFile { fileId }, reverse { txnId, clientKey }: Undo
// A refusal is 400 with a message; an expense not on the team is 404.
const Body = z.object({ action: z.enum(EXPENSE_ACTIONS) }).passthrough();

async function page(team: Awaited<ReturnType<typeof requireApiStaff>>["team"], itemId: string | null) {
  const loaded = await expensePage(team.id, itemId);
  return loaded ? expenseJson(loaded, teamWords(team.kind), todayISO(), teamPath(team, `finances/items/${itemId}`)) : null;
}

export const loader = apiRoute("teams.finances.expense", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  const json = await page(team, parseId(params.itemId));
  return json ? Response.json(json) : apiError(404, "not_found", "That expense isn't on this team.");
});

export const action = apiRoute("teams.finances.expense.action", async ({ request, params, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  const itemId = parseId(params.itemId);
  if (!(await expensePage(team.id, itemId))) return apiError(404, "not_found", "That expense isn't on this team.");
  const body = await readBody(request, Body);
  try {
    await expenseAction(team.id, user, itemId, body.action, jsonForm(body));
  } catch (e) {
    if (e instanceof LedgerError || e instanceof FormError) return apiError(400, "bad_request", e.message);
    throw e;
  }
  const json = await page(team, itemId);
  if (!json) return apiError(404, "not_found", "That expense isn't on this team.");
  return Response.json({ page: json });
});

import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { jsonForm } from "~/utils/finances-staff.server";
import { createExpense, expensePage, newExpenseOptions } from "~/utils/finances-expense.server";
import { expenseJson, newExpenseJson } from "~/utils/finances-expense-json";
import { FormError } from "~/utils/ledger-forms.server";
import { LedgerError } from "~/utils/ledger";
import { teamWords } from "~/utils/team-words";
import { teamPath } from "~/utils/team-path";
import { todayISO } from "~/utils/dates";

// New expense (finances.expenses), team.money.items-new.tsx.
//
// GET  /api/v1/teams/:teamId/finances/expenses -> 200 { categories, members, games, ... }:
//      what the New expense form offers
// POST the same { name, category, dueDate, details, refundable, refundableCents,
//      mode: "split" | "fixed", total, rounding: "dollar" | "cent",
//      share: ["player:<id>", ...], "weight:<key>": 2 | 1, "amount:<key>": "49.50",
//      gameId: [...] } -> 201 { id, page }   (page as GET .../expenses/:itemId)
// A refusal is 400 with a message.
const Body = z.object({ name: z.string() }).passthrough();

export const loader = apiRoute("teams.finances.expenses", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  const options = await newExpenseOptions(team.id);
  return Response.json(newExpenseJson(options, teamWords(team.kind), todayISO(), teamPath(team, "finances/items/new")));
});

export const action = apiRoute("teams.finances.expenses.create", async ({ request, params, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  const body = await readBody(request, Body);
  let id: string;
  try {
    id = await createExpense(team.id, user, jsonForm(body));
  } catch (e) {
    if (e instanceof LedgerError || e instanceof FormError) return apiError(400, "bad_request", e.message);
    throw e;
  }
  const page = await expensePage(team.id, id);
  if (!page) return apiError(404, "not_found", "That expense isn't on this team.");
  return Response.json({ id, page: expenseJson(page, teamWords(team.kind), todayISO(), teamPath(team, `finances/items/${id}`)) }, { status: 201 });
});

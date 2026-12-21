import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { financesOverview, financesOverviewAction, jsonForm } from "~/utils/finances-staff.server";
import { financesOverviewJson } from "~/utils/finances-staff-json";
import { FormError } from "~/utils/ledger-forms.server";
import { LedgerError } from "~/utils/ledger";
import { appOrigin } from "~/utils/receipts.server";
import { teamWords } from "~/utils/team-words";
import { teamPath } from "~/utils/team-path";
import { todayISO } from "~/utils/dates";

// The web's Finances tab (finances.overview, finances.record-payment), team.money.tsx.
//
// GET  /api/v1/teams/:teamId/finances -> 200 { today, words, summary, received, claims, families,
//      toInvoice, expenses, people, activity, payAccounts, methods, webPath }
// POST /api/v1/teams/:teamId/finances { action, ... } -> 200 { message, warn, finances }
//
// Actions, the same as the web page's forms and with the same field names:
// - recordReceived { paymentId, familyKey }: record a Venmo or Zelle payment (always emails a receipt)
// - dismissReceived { paymentId }: not a team payment
// - confirmClaim { claimId, cents, method, occurredOn, receipt, clientKey }: a family's "I sent a payment" arrived
// - dismissClaim { claimId }: it never arrived
// - reverse { txnId, clientKey }: Undo
// - sendReceipt { txnId }: email a family payment's receipt (again)
// `cents` is dollars as typed ("85" or "85.50"). A refusal is 400 with a
// message to show. Payment accounts are set up on the web (webPath).
const Body = z.object({ action: z.enum(["recordReceived", "dismissReceived", "confirmClaim", "dismissClaim", "reverse", "sendReceipt"]) }).passthrough();

async function overview(team: Awaited<ReturnType<typeof requireApiStaff>>["team"]) {
  return financesOverviewJson(await financesOverview(team), teamWords(team.kind), todayISO(), teamPath(team, "finances"));
}

export const loader = apiRoute("teams.finances", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  return Response.json(await overview(team));
});

export const action = apiRoute("teams.finances.action", async ({ request, params, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  const body = await readBody(request, Body);
  let note: { message?: string; warn?: boolean } | null = null;
  try {
    const result = await financesOverviewAction(team, user, body.action, jsonForm(body), appOrigin(request));
    note = result && typeof result === "object" ? (result as { message?: string; warn?: boolean }) : null;
  } catch (e) {
    if (e instanceof LedgerError || e instanceof FormError) return apiError(400, "bad_request", e.message);
    throw e;
  }
  return Response.json({ message: typeof note?.message === "string" ? note.message : null, warn: note?.warn === true, finances: await overview(team) });
});

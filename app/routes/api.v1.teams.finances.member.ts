import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { financesMember, financesMemberAction, jsonForm, readMember } from "~/utils/finances-staff.server";
import { financesMemberJson } from "~/utils/finances-staff-json";
import { FormError } from "~/utils/ledger-forms.server";
import { LedgerError, type Member } from "~/utils/ledger";
import { appOrigin } from "~/utils/receipts.server";
import { teamWords } from "~/utils/team-words";
import { teamPath } from "~/utils/team-path";
import { todayISO } from "~/utils/dates";

// One player's family or staff member on Finances (finances.overview,
// finances.record-payment), team.money.member.tsx.
//
// GET  /api/v1/teams/:teamId/finances/:memberType/:memberId -> 200 { name, balanceCents, shares,
//      history, payment, payBack, invoices, codes, methods, webPath, ... }   (memberType: player | staff)
// POST the same { action, ... } -> 200 { message, warn, page }
//
// Actions, with the web form's field names:
// - payment { cents, method, occurredOn, sibling: ["player:<id>"], payerName, memo, receipt, clientKey }
// - payBack { cents, method, occurredOn, memo, clientKey }
// - reverse { txnId, clientKey }: Undo
// - sendReceipt { txnId }
// - sendFamily { clientKey }: just this family's invoice; resendInvoice { invoiceId }: email a sent one again
// A refusal is 400 with a message; someone not on the team's books is 404.
const Body = z.object({ action: z.enum(["payment", "payBack", "reverse", "sendReceipt", "sendFamily", "resendInvoice"]) }).passthrough();

async function page(team: Awaited<ReturnType<typeof requireApiStaff>>["team"], member: Member, request: Request) {
  const loaded = await financesMember(team, member);
  if (!loaded) return null;
  return financesMemberJson(loaded, teamWords(team.kind), todayISO(), appOrigin(request), teamPath(team, `finances/${member.type}/${member.id}`));
}

export const loader = apiRoute("teams.finances.member", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  const member = readMember(params.memberType, params.memberId);
  const json = member ? await page(team, member, request) : null;
  return json ? Response.json(json) : apiError(404, "not_found", "They're not on this team's books.");
});

export const action = apiRoute("teams.finances.member.action", async ({ request, params, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  const member = readMember(params.memberType, params.memberId);
  if (!member) return apiError(404, "not_found", "They're not on this team's books.");
  const body = await readBody(request, Body);
  let note: { message?: string; warn?: boolean } | null = null;
  try {
    const result = await financesMemberAction(team, user, member, body.action, jsonForm(body), appOrigin(request));
    note = result && typeof result === "object" ? (result as { message?: string; warn?: boolean }) : null;
  } catch (e) {
    if (e instanceof LedgerError || e instanceof FormError) return apiError(400, "bad_request", e.message);
    throw e;
  }
  const json = await page(team, member, request);
  if (!json) return apiError(404, "not_found", "They're not on this team's books.");
  return Response.json({ message: typeof note?.message === "string" ? note.message : null, warn: note?.warn === true, page: json });
});

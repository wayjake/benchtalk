import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { jsonForm } from "~/utils/finances-staff.server";
import { INVOICE_ACTIONS, invoicesAction, invoicesPage } from "~/utils/finances-invoices.server";
import { invoiceEmailPreview, invoicesJson, receiptEmailPreview } from "~/utils/finances-invoices-json";
import { FormError } from "~/utils/ledger-forms.server";
import { LedgerError } from "~/utils/ledger";
import { appOrigin } from "~/utils/receipts.server";
import { teamWords } from "~/utils/team-words";
import { teamPath } from "~/utils/team-path";

// Invoices (finances.invoices), team.money.invoices.tsx.
//
// GET  /api/v1/teams/:teamId/finances/invoices -> 200 { intro, drafts, sent, invoiceEmail, receiptEmail, ... }
// POST the same { action, ... } -> 200 { page }, or for preview { preview }
//
// Actions, with the web form's field names:
// - send { family: [key], sendKey }: invoices the families picked with the saved email.
//   sendKey is one per screen, so a second tap sends nothing more
// - saveEmail { subject, body }, saveReceiptEmail { subject, body }: empty puts the default back
// - preview { email: "invoice" | "receipt", subject, body, family? }: the email as it would go out,
//   from words not saved yet; nothing is stored
// A refusal is 400 with a message.
const Body = z.object({ action: z.enum([...INVOICE_ACTIONS, "preview"]) }).passthrough();
const Preview = z.object({
  email: z.enum(["invoice", "receipt"]),
  subject: z.string().max(1000),
  body: z.string().max(20000),
  family: z.string().max(4000).nullish(),
});

export const loader = apiRoute("teams.finances.invoices", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  const page = await invoicesPage(team, user, appOrigin(request));
  return Response.json(invoicesJson(page, teamWords(team.kind), teamPath(team, "finances/invoices")));
});

export const action = apiRoute("teams.finances.invoices.action", async ({ request, params, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  const origin = appOrigin(request);
  const words = teamWords(team.kind);
  const body = await readBody(request, Body);

  if (body.action === "preview") {
    const p = Preview.safeParse(body);
    if (!p.success) return apiError(400, "bad_request", "Send the email's subject and body to preview.");
    const page = await invoicesPage(team, user, origin);
    const template = { subject: p.data.subject, body: p.data.body };
    const preview = p.data.email === "invoice" ? invoiceEmailPreview(page, words, template, p.data.family ?? null) : receiptEmailPreview(page, template);
    return Response.json({ preview });
  }

  try {
    await invoicesAction(team, user, body.action, jsonForm(body), origin);
  } catch (e) {
    if (e instanceof LedgerError || e instanceof FormError) return apiError(400, "bad_request", e.message);
    throw e;
  }
  const page = await invoicesPage(team, user, origin);
  return Response.json({ page: invoicesJson(page, words, teamPath(team, "finances/invoices")) });
});

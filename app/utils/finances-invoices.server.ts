// The Invoices page, shared by the web (team.money.invoices.tsx) and the apps
// (/api/v1/teams/:teamId/finances/invoices): what's ready to send, every sent
// invoice, and the invoice and receipt emails. Actions throw FormError or
// LedgerError with a message to show.

import { eq } from "drizzle-orm";
import { db, teams } from "~/db";
import { invoicePreview, payPath, saveInvoiceTemplate, sendInvoices, teamInvoices } from "~/utils/billing.server";
import { FormError, type FormLike } from "~/utils/ledger-forms.server";
import { DEFAULT_INVOICE_BODY, DEFAULT_INVOICE_SUBJECT, cleanTemplate } from "~/utils/invoice-email";
import { DEFAULT_RECEIPT_BODY, DEFAULT_RECEIPT_SUBJECT, cleanReceiptTemplate } from "~/utils/receipt-email";
import { latestReceiptPreview, saveReceiptTemplate } from "~/utils/receipts.server";
import { teamWords } from "~/utils/team-words";
import { todayISO } from "~/utils/dates";

type Team = Pick<typeof teams.$inferSelect, "id" | "name" | "kind">;
type Sender = { id: string; name: string | null; email: string };

export const coachName = (user: Sender) => user.name || user.email.split("@")[0];

export async function invoicesPage(team: Team, user: Sender, origin: string) {
  const [preview, sent, saved] = await Promise.all([
    invoicePreview(team.id),
    teamInvoices(team.id),
    // Read now, not from the team the request started with, so a save shows straight away
    db.query.teams.findFirst({
      where: eq(teams.id, team.id),
      columns: { invoiceEmailSubject: true, invoiceEmailBody: true, receiptEmailSubject: true, receiptEmailBody: true },
    }),
  ]);
  const coach = coachName(user);
  return {
    teamName: team.name,
    coachName: coach,
    template: { subject: saved?.invoiceEmailSubject ?? DEFAULT_INVOICE_SUBJECT, body: saved?.invoiceEmailBody ?? DEFAULT_INVOICE_BODY },
    preview: {
      ...preview,
      drafts: preview.drafts.map((d) => ({ ...d, payUrl: `${origin}${payPath(team.id, d.familyKey) ?? "/pay/…"}` })),
    },
    sampleUrl: `${origin}/pay/…`,
    sent: sent.map((inv) => ({ ...inv, payUrl: inv.payPath ? `${origin}${inv.payPath}` : null })),
    receiptTemplate: { subject: saved?.receiptEmailSubject ?? DEFAULT_RECEIPT_SUBJECT, body: saved?.receiptEmailBody ?? DEFAULT_RECEIPT_BODY },
    receiptLatest: await latestReceiptPreview(team.id, coach, origin),
    receiptSample: {
      team: team.name,
      coach,
      family: "Alex Sample",
      players: ["Alex Sample"],
      cents: 8500,
      method: "Venmo",
      date: todayISO(),
      balanceCents: 0,
      payUrl: `${origin}/pay/…` as string | null,
    },
  };
}

export type InvoicesPage = Awaited<ReturnType<typeof invoicesPage>>;

export const INVOICE_ACTIONS = ["send", "saveEmail", "saveReceiptEmail"] as const;

const typed = (form: FormLike, name: string) => String(form.get(name) ?? "");

export async function invoicesAction(team: Team, user: Sender, intent: string, form: FormLike, origin: string) {
  switch (intent) {
    case "saveEmail":
      await saveInvoiceTemplate(team.id, cleanTemplate(typed(form, "subject"), typed(form, "body")));
      return;
    case "saveReceiptEmail":
      await saveReceiptTemplate(team.id, cleanReceiptTemplate(typed(form, "subject"), typed(form, "body")));
      return;
    case "send": {
      const key = typed(form, "sendKey");
      if (!key) throw new FormError("Reload the page and try again");
      const families = form.getAll("family").map(String).filter(Boolean);
      if (families.length === 0) throw new FormError(`Pick at least one ${teamWords(team.kind).family} to send to`);
      // The web sends what's in its editor, which is what goes out; the apps send the saved email
      if (form.get("subject") !== null || form.get("body") !== null) {
        await saveInvoiceTemplate(team.id, cleanTemplate(typed(form, "subject"), typed(form, "body")));
      }
      await sendInvoices(team.id, user.id, key, origin, families);
      return;
    }
    default:
      throw new FormError("Unknown action");
  }
}

// The Invoices page as the apps get it (GET /api/v1/teams/:teamId/finances/invoices),
// with the same sentences as the web's page (team.money.invoices.tsx), and the
// email previews the apps ask for while editing. Pure: tested in
// finances-invoices-json.test.ts. Every amount is whole cents, named `...Cents`.

import type { Cents } from "./money.ts";
import type { TeamKind } from "./team-words.ts";
import {
  BODY_MAX,
  DEFAULT_INVOICE_BODY,
  DEFAULT_INVOICE_SUBJECT,
  SUBJECT_MAX,
  invoiceLineLabel,
  invoicePlaceholders,
  refundableFootnote,
  refundableLineText,
  refundableTotal,
  renderInvoiceEmail,
} from "./invoice-email.ts";
import { DEFAULT_RECEIPT_BODY, DEFAULT_RECEIPT_SUBJECT, receiptPlaceholders, renderReceiptEmail, type ReceiptEmailData } from "./receipt-email.ts";
import { invoiceStatus } from "./finances-staff-json.ts";

type Words = { kind: TeamKind; family: string; families: string; Families: string; parentEmail: string };

type DraftIn = {
  familyKey: string;
  familyName: string;
  lines: { who: string; label: string; cents: Cents; refundableCents: Cents }[];
  totalCents: Cents;
  balanceCents: Cents;
  emails: string[];
  players: string[];
  payUrl: string;
};

type SentIn = {
  id: string;
  number: number;
  familyName: string;
  issuedAt: string;
  totalCents: Cents;
  paid: Cents;
  remaining: Cents;
  lines: { label: string; cents: Cents; refundableCents: Cents }[];
  payUrl: string | null;
};

export type InvoicesPageIn = {
  teamName: string;
  coachName: string;
  template: { subject: string; body: string };
  preview: { drafts: DraftIn[]; totalCents: Cents; nextNumber: number };
  sampleUrl: string;
  sent: SentIn[];
  receiptTemplate: { subject: string; body: string };
  receiptLatest: ReceiptEmailData | null;
  receiptSample: ReceiptEmailData;
};

const isStaff = (key: string) => key.startsWith("staff:");

function lineJson(l: { label: string; cents: Cents; refundableCents: Cents }) {
  return { label: l.label, cents: l.cents, refundable: l.refundableCents > 0 ? refundableLineText(l.refundableCents) : null };
}

function footnote(lines: { refundableCents: Cents }[]) {
  const total = refundableTotal(lines);
  return total > 0 ? refundableFootnote(total) : null;
}

/** "paid" and "money back" in green, "$20.00 left" in amber, "due" plain */
export function statusTone(inv: { totalCents: Cents; paid: Cents; remaining: Cents }): "success" | "warning" | "neutral" {
  if (inv.totalCents <= 0 || inv.remaining === 0) return "success";
  return inv.paid > 0 ? "warning" : "neutral";
}

function draftJson(d: DraftIn, words: Words) {
  const several = new Set(d.lines.map((l) => l.who)).size > 1;
  const staff = isStaff(d.familyKey);
  return {
    key: d.familyKey,
    name: d.familyName,
    totalCents: d.totalCents,
    lines: d.lines.map((l) => lineJson({ ...l, label: invoiceLineLabel(l.label, l.who, several) })),
    footnote: footnote(d.lines),
    // Where it goes, as the web's card says it
    to: staff
      ? "Staff: they see it in the app, no email"
      : d.emails.length === 0
        ? `No ${words.parentEmail} on file, so no email goes out`
        : `To ${d.emails.join(", ")}`,
    noEmail: !staff && d.emails.length === 0,
    emailed: !staff,
  };
}

function editorJson(saved: { subject: string; body: string }, defaults: { subject: string; body: string }, placeholders: { key: string; label: string; hint: string }[]) {
  return {
    subject: saved.subject,
    body: saved.body,
    defaultSubject: defaults.subject,
    defaultBody: defaults.body,
    subjectMax: SUBJECT_MAX,
    bodyMax: BODY_MAX,
    placeholders: placeholders.map((p) => ({ key: p.key, label: p.label, hint: p.hint, token: `{${p.key}}` })),
  };
}

export function invoicesJson(p: InvoicesPageIn, words: Words, webPath: string) {
  const emailable = p.preview.drafts.filter((d) => !isStaff(d.familyKey));
  return {
    intro:
      words.kind === "adult"
        ? "One bill per player, with every share not yet invoiced. Each player gets it by email with a link to pay, no sign-in needed. Once sent, an invoice never changes: anything later goes on the next one."
        : "One bill per family, with every share not yet invoiced, for all their kids. Each family gets it by email with a link to pay, no sign-in needed. Once sent, an invoice never changes: anything later goes on the next one.",
    nextNumber: p.preview.nextNumber,
    totalCents: p.preview.totalCents,
    drafts: p.preview.drafts.map((d) => draftJson(d, words)),
    emptyText: "When you add an expense or change who shares one, it shows up here until you send it.",
    sendNote: `Each ${words.family} picked gets their invoice by email and a notification. Once sent, an invoice never changes.`,
    sent: p.sent.map((inv) => ({
      id: inv.id,
      number: inv.number,
      name: inv.familyName,
      issuedOn: inv.issuedAt.slice(0, 10),
      totalCents: inv.totalCents,
      status: invoiceStatus(inv),
      tone: statusTone(inv),
      lines: inv.lines.map(lineJson),
      footnote: footnote(inv.lines),
      payUrl: inv.payUrl,
    })),
    invoiceEmail: {
      ...editorJson(p.template, { subject: DEFAULT_INVOICE_SUBJECT, body: DEFAULT_INVOICE_BODY }, invoicePlaceholders(words.kind)),
      intro: `The same email goes to every ${words.family}, with their own details filled in. A blank line starts a new paragraph.`,
      insertHint: `Line items, the amount due and the pay button are filled in for each ${words.family}. The pay button is added at the end if you leave it out.`,
      // Who the preview can be shown for; none means a sample family
      previewFor: emailable.map((d) => ({ key: d.familyKey, name: d.familyName })),
    },
    receiptEmail: {
      ...editorJson(p.receiptTemplate, { subject: DEFAULT_RECEIPT_SUBJECT, body: DEFAULT_RECEIPT_BODY }, receiptPlaceholders(words.kind)),
      intro: `${words.Families} get it when you record a Venmo or Zelle payment from Payments to confirm, when you tick “Email the ${words.family} a receipt” on a payment, or when you send one later from their page.`,
      insertHint: "A blank line starts a new paragraph. It never says who paid or shows your staff notes.",
      previewFor: [] as { key: string; name: string }[],
    },
    webPath,
  };
}

/**
 * The invoice email as one family would get it, from the words being edited:
 * the number it'd get if every family were sent now, in the page's order.
 * With no key, or a staff member's, the first family; with none, a sample.
 */
export function invoiceEmailPreview(p: InvoicesPageIn, words: Words, template: { subject: string; body: string }, familyKey: string | null) {
  const emailable = p.preview.drafts.filter((d) => !isStaff(d.familyKey));
  const draft = emailable.find((d) => d.familyKey === familyKey) ?? emailable[0] ?? null;
  const index = draft ? p.preview.drafts.findIndex((d) => d.familyKey === draft.familyKey) : 0;
  const several = draft ? new Set(draft.lines.map((l) => l.who)).size > 1 : false;
  const email = renderInvoiceEmail(
    template,
    draft
      ? {
          team: p.teamName,
          coach: p.coachName,
          number: p.preview.nextNumber + index,
          family: draft.familyName,
          players: draft.players,
          lines: draft.lines.map((l) => ({ label: invoiceLineLabel(l.label, l.who, several), cents: l.cents, refundableCents: l.refundableCents })),
          totalCents: draft.totalCents,
          balanceCents: draft.balanceCents,
          payUrl: draft.payUrl,
        }
      : {
          team: p.teamName,
          coach: p.coachName,
          number: p.preview.nextNumber,
          family: "Alex Sample",
          players: ["Alex Sample"],
          lines: [{ label: "Tournament entry", cents: 11600 }],
          totalCents: 11600,
          balanceCents: 11600,
          payUrl: p.sampleUrl,
        }
  );
  return {
    for: draft ? draft.familyName : `A sample ${words.family}`,
    to: draft ? (draft.emails.length ? draft.emails.join(", ") : `No ${words.parentEmail} on file`) : words.kind === "adult" ? "Each player" : "Each family's parents",
    subject: email.subject,
    text: email.text,
    html: email.html,
  };
}

/** The receipt email with the team's latest payment, or a sample one */
export function receiptEmailPreview(p: InvoicesPageIn, template: { subject: string; body: string }) {
  const sample = p.receiptLatest ?? p.receiptSample;
  const email = renderReceiptEmail(template, sample);
  return {
    for: p.receiptLatest ? `${sample.family}'s latest payment` : "A sample payment",
    to: p.receiptLatest ? sample.family : "Each family's parents",
    subject: email.subject,
    text: email.text,
    html: email.html,
  };
}

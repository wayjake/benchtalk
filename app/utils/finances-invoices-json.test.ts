import { test } from "node:test";
import assert from "node:assert/strict";
import { invoiceEmailPreview, invoicesJson, receiptEmailPreview, statusTone, type InvoicesPageIn } from "./finances-invoices-json.ts";
import { DEFAULT_INVOICE_BODY, DEFAULT_INVOICE_SUBJECT } from "./invoice-email.ts";

const words = { kind: "youth" as const, family: "family", families: "families", Families: "Families", parentEmail: "parent email" };

const page = (over: Partial<InvoicesPageIn> = {}): InvoicesPageIn => ({
  teamName: "Riverside Rockets",
  coachName: "Sam",
  template: { subject: DEFAULT_INVOICE_SUBJECT, body: DEFAULT_INVOICE_BODY },
  preview: {
    nextNumber: 7,
    totalCents: 33000,
    drafts: [
      {
        familyKey: "players:a,b",
        familyName: "Ava & Ruby Lopez",
        lines: [
          { who: "Ava Lopez", label: "Cup entry", cents: 10000, refundableCents: 4000 },
          { who: "Ruby Lopez", label: "Cup entry", cents: 10000, refundableCents: 4000 },
        ],
        totalCents: 20000,
        balanceCents: 26000,
        emails: ["maria@example.com"],
        players: ["Ava Lopez", "Ruby Lopez"],
        payUrl: "https://x/pay/1",
      },
      {
        familyKey: "staff:s1",
        familyName: "Coach Sam",
        lines: [{ who: "Coach Sam", label: "Cup entry", cents: 5000, refundableCents: 0 }],
        totalCents: 5000,
        balanceCents: 5000,
        emails: [],
        players: [],
        payUrl: "https://x/pay/…",
      },
      {
        familyKey: "players:c",
        familyName: "Chloe Nguyen",
        lines: [{ who: "Chloe Nguyen", label: "Cup entry", cents: 8000, refundableCents: 0 }],
        totalCents: 8000,
        balanceCents: 8000,
        emails: [],
        players: ["Chloe Nguyen"],
        payUrl: "https://x/pay/2",
      },
    ],
  },
  sampleUrl: "https://x/pay/…",
  sent: [
    {
      id: "i1",
      number: 6,
      familyName: "Chloe Nguyen",
      issuedAt: "2026-12-01 10:00:00",
      totalCents: 9000,
      paid: 4000,
      remaining: 5000,
      lines: [{ label: "Referee fees", cents: 9000, refundableCents: 0 }],
      payUrl: "https://x/pay/2",
    },
  ],
  receiptTemplate: { subject: "", body: "" },
  receiptLatest: null,
  receiptSample: { team: "Riverside Rockets", coach: "Sam", family: "Alex Sample", players: ["Alex Sample"], cents: 8500, method: "Venmo", date: "2026-12-21", balanceCents: 0, payUrl: null },
  ...over,
});

test("drafts say where each one goes, name the kid on each line, and add up what could come back", () => {
  const json = invoicesJson(page(), words, "/dashboard/team/abc/finances/invoices");
  const [lopez, staff, chloe] = json.drafts;
  assert.equal(lopez.to, "To maria@example.com");
  assert.equal(lopez.emailed, true);
  assert.deepEqual(lopez.lines.map((l) => l.label), ["Cup entry (Ava)", "Cup entry (Ruby)"]);
  assert.match(lopez.lines[0].refundable ?? "", /\$40\.00 refundable/);
  assert.match(lopez.footnote ?? "", /\$80\.00/);
  assert.equal(staff.to, "Staff: they see it in the app, no email");
  assert.equal(staff.emailed, false);
  assert.equal(chloe.noEmail, true);
  assert.equal(chloe.to, "No parent email on file, so no email goes out");
  assert.equal(chloe.lines[0].label, "Cup entry");
  assert.equal(chloe.footnote, null);
  // Staff never get the email, so they can't be previewed
  assert.deepEqual(json.invoiceEmail.previewFor.map((f) => f.key), ["players:a,b", "players:c"]);
});

test("sent invoices carry their state and tone", () => {
  const [inv] = invoicesJson(page(), words, "/x").sent;
  assert.equal(inv.issuedOn, "2026-12-01");
  assert.equal(inv.status, "$50.00 left");
  assert.equal(inv.tone, "warning");
  assert.equal(statusTone({ totalCents: 100, paid: 100, remaining: 0 }), "success");
  assert.equal(statusTone({ totalCents: -100, paid: 0, remaining: 0 }), "success");
  assert.equal(statusTone({ totalCents: 100, paid: 0, remaining: 100 }), "neutral");
});

test("the invoice preview numbers it by its place on the page and fills in the family", () => {
  const p = page();
  const pv = invoiceEmailPreview(p, words, { subject: "{team} #{number} for {family}", body: "Hi {players}" }, "players:c");
  assert.equal(pv.subject, "Riverside Rockets #9 for Chloe Nguyen");
  assert.equal(pv.to, "No parent email on file");
  assert.match(pv.text, /^Hi Chloe/);
  // The pay link is added when the words leave it out
  assert.match(pv.text, /https:\/\/x\/pay\/2/);
  // A staff key or none falls back to the first family
  assert.equal(invoiceEmailPreview(p, words, { subject: "{family}", body: "" }, "staff:s1").for, "Ava & Ruby Lopez");
  assert.equal(invoiceEmailPreview(p, words, { subject: "", body: "" }, null).to, "maria@example.com");
});

test("with nothing to send, the preview uses a sample family", () => {
  const p = page({ preview: { nextNumber: 1, totalCents: 0, drafts: [] } });
  const pv = invoiceEmailPreview(p, words, { subject: "#{number} {family}", body: "" }, null);
  assert.equal(pv.subject, "#1 Alex Sample");
  assert.equal(pv.for, "A sample family");
});

test("the receipt preview uses the latest payment when there is one", () => {
  const sample = receiptEmailPreview(page(), { subject: "{amount} from {family}", body: "" });
  assert.equal(sample.subject, "$85.00 from Alex Sample");
  assert.equal(sample.for, "A sample payment");
  const latest = receiptEmailPreview(
    page({ receiptLatest: { team: "Riverside Rockets", coach: "Sam", family: "Maria Lopez", players: ["Ava Lopez"], cents: 2500, method: "Zelle", date: "2026-12-20", balanceCents: 1000, payUrl: "https://x/pay/1" } }),
    { subject: "{amount} by {method}", body: "{balance}" }
  );
  assert.equal(latest.subject, "$25.00 by Zelle");
  assert.equal(latest.for, "Maria Lopez's latest payment");
  assert.match(latest.text, /You still owe \$10\.00/);
});

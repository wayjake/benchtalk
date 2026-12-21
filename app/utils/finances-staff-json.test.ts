import { test } from "node:test";
import assert from "node:assert/strict";
import { accountStatus, canUndo, financesMemberJson, financesOverviewJson, invoiceStatus, matchHint, receiptNote } from "./finances-staff-json.ts";

const youth = { kind: "youth" as const, family: "family", families: "families", Families: "Families", parentEmail: "parent email" };
const adult = { kind: "adult" as const, family: "player", families: "players", Families: "Players", parentEmail: "email" };

test("Undo is offered on payments and payouts, never on shares or undone rows", () => {
  assert.equal(canUndo("payment", false), true);
  assert.equal(canUndo("expense", false), true);
  assert.equal(canUndo("payment", true), false);
  for (const kind of ["charge", "adjust", "settle", "reversal"]) assert.equal(canUndo(kind, false), false, kind);
});

test("says how a payment email was matched", () => {
  assert.equal(matchHint({ provider: "zelle", matchedBy: "invoice", payerName: "X" }, youth), "Matched by the invoice number in the memo.");
  assert.equal(matchHint({ provider: "venmo", matchedBy: "ref", payerName: "X" }, youth), "Matched by the ref code in the note.");
  assert.equal(matchHint({ provider: "venmo", matchedBy: "name", payerName: "Maria Lopez" }, youth), "A parent in this family is named Maria Lopez. Check it's them.");
  assert.equal(matchHint({ provider: "venmo", matchedBy: "name", payerName: "Ava" }, adult), "This player is named Ava. Check it's them.");
  assert.equal(matchHint({ provider: "venmo", matchedBy: null, payerName: "X" }, youth), null);
});

test("receipt notes and invoice states", () => {
  assert.equal(receiptNote({ staff: true, hasEmail: true }, youth), "");
  assert.equal(receiptNote({ staff: false, hasEmail: false }, youth), "There's no parent email on file, so no receipt goes out.");
  assert.equal(invoiceStatus({ totalCents: -500, paid: 0, remaining: 0 }), "money back");
  assert.equal(invoiceStatus({ totalCents: 8500, paid: 8500, remaining: 0 }), "paid");
  assert.equal(invoiceStatus({ totalCents: 8500, paid: 6500, remaining: 2000 }), "$20.00 left");
  assert.equal(invoiceStatus({ totalCents: 8500, paid: 0, remaining: 8500 }), "due");
  assert.equal(accountStatus(null), "Set up matching payments");
  assert.equal(accountStatus("2026-12-03 18:00:00"), "Matching payments. Last one Dec 3.");
});

test("the tab: totals, a matched payment with its warnings, and who can be picked", () => {
  const json = financesOverviewJson(
    {
      cash: 50000,
      totals: { owedToTeam: 17000, notInvoiced: 3000, dueBackToFamilies: 1000, owedToStaff: 4000 },
      payAccounts: [{ id: "a", provider: "venmo", handle: "coach-sam", name: null, lastEmailAt: null }],
      items: [{ item: { id: "i", name: "Ref fees", category: "ref_fees", dueDate: null, refundable: false, settledAt: null }, total: 30000, collected: 10000, stillOwed: 17000, passedOn: 0, notInvoiced: 3000 }],
      people: [{ type: "player", id: "p", name: "Ava Lopez", detail: null, balance: 8500, notInvoiced: 3000 }],
      claims: [{ id: "c", cents: 8500, method: "venmo", from: "Maria Lopez", forNames: ["Ava Lopez"], note: null, createdAt: "2026-12-01", hasEmail: false }],
      receivedPayments: [
        { id: "v", provider: "venmo", payerName: "Maria Lopez", cents: 8500, note: "INV 4", paidOn: "2026-12-02", verified: false, familyKey: "f1", matchedBy: "invoice", coversClaim: true, alreadyRecorded: "2026-12-01" },
        { id: "w", provider: "zelle", payerName: "ROBERT CHEN", cents: 4000, note: null, paidOn: null, verified: true, familyKey: "gone", matchedBy: "name", coversClaim: false, alreadyRecorded: null },
      ],
      families: [{ key: "f1", name: "Ava's family", staff: false, hasEmail: true }, { key: "staff:s", name: "Sam", staff: true, hasEmail: false }],
      toInvoice: { families: 0, totalCents: 0 },
      activity: [{ id: "t", kind: "charge", text: "Ava's share", cents: 8500, occurredOn: "2026-12-01", by: null, memo: null, reversed: false, receipt: null }],
    },
    youth,
    "2026-12-21",
    "/dashboard/team/abc1234/finances",
  );
  assert.deepEqual(json.summary.map((s) => [s.id, s.cents]), [["balance", 45000], ["owed", 20000], ["staff", 4000], ["dueBack", 1000]]);
  assert.equal(json.summary[0].hint, "$500.00 held, less $40.00 staff fronted and $10.00 due back to families");
  const [v, w] = json.received;
  assert.equal(v.matchHint, "Matched by the invoice number in the note.");
  assert.equal(v.warnings.length, 2);
  assert.match(v.warnings[1], /already recorded on Dec 1/);
  assert.equal(v.alsoConfirms, "This also confirms the payment they told you about.");
  assert.equal(w.familyKey, null, "a family that isn't on the team any more isn't preselected");
  assert.equal(w.matchHint, null);
  assert.equal(json.claims[0].receiptNote, "There's no parent email on file for this family.");
  assert.deepEqual(json.families.map((f) => f.receiptNote), ["The family gets a receipt by email.", null]);
  assert.equal(json.toInvoice, null);
  assert.equal(json.expenses[0].stillOwedCents, 20000);
  assert.equal(json.people[0].balanceCents, 11500);
  assert.equal(json.activity[0].canUndo, false);
  assert.equal(json.payAccounts[0].label, "@coach-sam");
});

test("one family: shares, history with receipts, siblings ticked when they owe, and the pay link", () => {
  const json = financesMemberJson(
    {
      member: { type: "player", id: "p" },
      name: "Ava Lopez",
      detail: null,
      onTeam: true,
      hasEmail: true,
      cash: 2000,
      statement: { balance: -3000, owed: 0, dueBack: 3000, unapplied: 3000, items: [{ itemId: "i", charged: 8500, covered: 0, credited: 0, paid: 8500, remaining: 0 }] },
      items: [{ id: "i", name: "Ref fees" }],
      history: [
        { txnId: "t2", kind: "payment", cents: -11500, itemName: null, fundName: null, method: "venmo", payerName: "Grandma", memo: null, occurredOn: "2026-12-02", reversed: false },
        { txnId: "t1", kind: "charge", cents: 8500, itemName: "Ref fees", fundName: null, method: null, payerName: null, memo: null, occurredOn: "2026-12-01", reversed: false },
      ],
      receipts: { t2: { lastAt: "2026-12-02 10:00:00", count: 1 } },
      siblings: [{ key: "player:q", label: "Leo Lopez", owed: 4000 }, { key: "player:r", label: "Mia Lopez", owed: 0 }],
      family: { key: "f", name: "Ava & Leo's family", size: 2 },
      preview: null,
      invoices: [{ id: "n", number: 4, issuedAt: "2026-12-01T10:00:00Z", totalCents: 8500, paid: 8500, remaining: 0, payPath: "/pay/x" }],
      codes: [{ userId: "u", name: "Maria", code: "BT-7Q" }],
    },
    youth,
    "2026-12-21",
    "https://benchtalk.app",
    "/dashboard/team/abc1234/finances/player/p",
  );
  assert.equal(json.history[0].text, "Payment · Venmo · from Grandma");
  assert.deepEqual(json.history[0].receipt, { lastAt: "2026-12-02 10:00:00", count: 1 });
  assert.equal(json.history[1].receipt, null);
  assert.equal(json.history[1].canUndo, false);
  assert.deepEqual(json.payment.siblings.map((s) => s.ticked), [true, false]);
  assert.equal(json.payment.suggestedCents, null);
  assert.equal(json.payBack?.suggestedCents, 2000, "no more than the team holds");
  assert.equal(json.credit, "$30.00 in credit: it pays toward their next invoice, or you can pay it back.");
  assert.equal(json.invoices?.familyName, "Ava & Leo's family");
  assert.deepEqual(json.invoices?.sent[0], { id: "n", number: 4, issuedOn: "2026-12-01", totalCents: 8500, status: "paid", payUrl: "https://benchtalk.app/pay/x" });
});

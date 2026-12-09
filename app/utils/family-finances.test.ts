import { test } from "node:test";
import assert from "node:assert/strict";
import { familyFinancesJson, familyLineText, invoiceStatus, payNote, shareRefundableText, type FamilyTeamMoneyIn } from "./family-finances.ts";

const team = (over: Partial<FamilyTeamMoneyIn> = {}): FamilyTeamMoneyIn => ({
  teamId: "team-a",
  teamName: "Rockets",
  payAccounts: [
    { id: "acc-v", provider: "venmo", handle: "rockets-team", name: "Dana Wells" },
    { id: "acc-z", provider: "zelle", handle: "dana@example.com", name: "Dana Wells" },
  ],
  refCode: "K7Q2",
  kids: [
    { playerId: "p1", name: "Ava Lopez", statement: { items: [{ itemId: "i1", charged: 4500, covered: 0, credited: 0, remaining: 4500 }] } },
    { playerId: "p2", name: "Ruby Lopez", statement: { items: [{ itemId: "i1", charged: 4500, covered: 4500, credited: 0, remaining: 0 }] } },
  ],
  items: [{ id: "i1", name: "Fall referee fees", details: "8 games", dueDate: "2026-11-30", refundable: true, refundableCents: 40000, totalCents: 110000 }],
  history: [
    { txnId: "t2", playerId: "p1", kind: "payment", cents: -6000, itemName: null, fundName: null, memo: "from my husband", method: "venmo", paidByYou: true, occurredOn: "2026-11-24", reversed: false },
    { txnId: "t1", playerId: "p1", kind: "charge", cents: 4500, itemName: "Fall referee fees", fundName: null, memo: null, method: null, paidByYou: false, occurredOn: "2026-11-20", reversed: false },
    { txnId: "t1", playerId: "p2", kind: "charge", cents: 4500, itemName: "Fall referee fees", fundName: null, memo: null, method: null, paidByYou: false, occurredOn: "2026-11-20", reversed: false },
    { txnId: "t0", playerId: "p1", kind: "payment", cents: -100, itemName: null, fundName: null, memo: null, method: "cash", paidByYou: false, occurredOn: "2026-11-19", reversed: true },
  ],
  pending: [{ id: "c1", cents: 1000, method: "zelle", createdAt: "2026-12-01 10:00:00" }],
  owed: 4500,
  dueBack: 0,
  invoices: [
    {
      id: "inv1",
      number: 3,
      issuedAt: "2026-11-20 18:00:00",
      totalCents: 9000,
      paid: 2000,
      remaining: 7000,
      lines: [
        { label: "Fall referee fees (Ava)", cents: 4500, refundableCents: 1636, playerId: "p1", itemId: "i1" },
        { label: "Fall referee fees (Ruby)", cents: 4500, refundableCents: 0, playerId: "p2", itemId: "i1" },
      ],
    },
  ],
  ...over,
});

test("what never leaves: a payment's memo, invoice pay links, funds", () => {
  const out = familyFinancesJson([{ ...team(), funds: [{ id: "f", name: "Savings", balance: 1 }], invoices: team().invoices.map((i) => ({ ...i, payPath: "/pay/x", familyKey: "k" })) } as FamilyTeamMoneyIn]);
  const json = JSON.stringify(out);
  assert.equal(json.includes("from my husband"), false);
  assert.equal(json.includes("/pay/x"), false);
  assert.equal(json.includes("familyKey"), false);
  assert.equal(json.includes("Savings"), false);
  assert.equal(json.includes("Dana Wells"), true, "The account's own name is shown, as on the web");
});

test("every row has its own id, even a transaction over two kids", () => {
  const [t] = familyFinancesJson([team()]).teams;
  const ids = [...t.history.map((h) => h.id), ...t.shares.map((s) => s.id), ...t.invoices.flatMap((i) => i.lines.map((l) => l.id))];
  assert.equal(new Set(ids).size, ids.length);
  assert.equal(t.history.length, 3, "Reversed lines are left out");
});

test("history words and signs", () => {
  const [t] = familyFinancesJson([team()]).teams;
  assert.deepEqual(t.history.map((h) => [h.text, h.kidName, h.amountCents]), [
    ["You paid · Venmo", "Ava", -6000],
    ["Share of Fall referee fees", "Ava", 4500],
    ["Share of Fall referee fees", "Ruby", 4500],
  ]);
  assert.equal(familyLineText({ kind: "payment", itemName: null, fundName: null, method: null, paidByYou: false }), "Payment received");
  assert.equal(familyLineText({ kind: "credit", itemName: "Tournament", fundName: null, method: null, paidByYou: false }), "Refund on Tournament");
});

test("how to pay: a Venmo link with the amount and note, Zelle to copy", () => {
  const [t] = familyFinancesJson([team()]).teams;
  assert.equal(t.pay.note, payNote("Rockets", "K7Q2"));
  const [venmo, zelle] = t.pay.accounts;
  assert.equal(venmo.label, "@rockets-team");
  assert.match(venmo.payUrl!, /^https:\/\/venmo\.com\/rockets-team\?txn=pay&amount=45\.00&note=Rockets%20%C2%B7%20ref%20K7Q2&audience=private$/);
  assert.equal(zelle.payUrl, null);
  assert.equal(zelle.label, "dana@example.com");
});

test("I sent a payment: offered for what's owed beyond what they already said they sent", () => {
  const [t] = familyFinancesJson([team()]).teams;
  assert.deepEqual(t.claim, { suggestedCents: 3500, method: "venmo" });
  assert.equal(familyFinancesJson([team({ pending: [{ id: "c1", cents: 4500, method: "zelle", createdAt: "" }] })]).teams[0].claim, null);
  const owedBack = familyFinancesJson([team({ owed: 0, dueBack: 1200, pending: [] })]).teams[0];
  assert.equal(owedBack.claim, null);
  assert.equal(owedBack.dueBackCents, 1200);
  assert.equal(owedBack.pay.accounts[0].payUrl, null, "Nothing to pay, no link");
});

test("invoices: status words, refundable lines and footnote", () => {
  const [inv] = familyFinancesJson([team()]).teams[0].invoices;
  assert.equal(inv.issuedOn, "2026-11-20");
  assert.deepEqual([inv.status, inv.label], ["partPaid", "$70.00 left"]);
  assert.match(inv.lines[0].refundableText!, /\$16\.36/);
  assert.equal(inv.lines[1].refundableText, null);
  assert.match(inv.footnote!, /\$16\.36/);
  assert.deepEqual(invoiceStatus({ totalCents: -500, paid: 0, remaining: 0 }), { status: "moneyBack", label: "Money back" });
  assert.deepEqual(invoiceStatus({ totalCents: 500, paid: 0, remaining: 500 }), { status: "due", label: "Due" });
  assert.deepEqual(invoiceStatus({ totalCents: 500, paid: 500, remaining: 0 }), { status: "paid", label: "Paid" });
});

test("shares: per kid, covered or what's left, refundable words", () => {
  const [t] = familyFinancesJson([team()]).teams;
  assert.deepEqual(t.shares.map((s) => [s.kidName, s.status, s.label, s.dueDate]), [
    ["Ava", "owed", "$45.00 left", "2026-11-30"],
    ["Ruby", "covered", "Covered by the team", null],
  ]);
  assert.equal(t.shares[0].refundableText, "$400.00 of the $1,100.00 total can come back. Whatever does is shared out when the coach settles up.");
  assert.equal(shareRefundableText({ refundable: false, refundableCents: null, totalCents: null }), null);
  assert.equal(shareRefundableText({ refundable: true, refundableCents: null, totalCents: null }), "Some or all of it can come back. Whatever does is shared out when the coach settles up.");
});

test("one kid: no names on rows; nothing yet", () => {
  const one = team({ kids: [team().kids[0]], history: [], pending: [], invoices: [] });
  const [t] = familyFinancesJson([one]).teams;
  assert.equal(t.shares[0].kidName, null);
  assert.equal(t.nothingYet, true);
  assert.equal(familyFinancesJson([]).multipleTeams, false);
  assert.deepEqual(familyFinancesJson([]).teams, []);
});

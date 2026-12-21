import { test } from "node:test";
import assert from "node:assert/strict";
import { expenseFigures, expenseJson, matchTotalJson, newExpenseJson, settleJson } from "./finances-expense-json.ts";

const words = { family: "family", families: "families", Families: "Families" };

const item = {
  id: "i1",
  name: "Surf Cup hotel",
  category: "lodging_travel" as const,
  details: null,
  dueDate: null,
  refundable: true,
  refundableCents: null,
  shareMode: "split" as const,
  totalCents: 110000,
  rounding: "dollar" as const,
  unitCents: null,
  settledAt: null,
};
const summary = { charged: 0, collected: 0, stillOwed: 0, passedOn: 0, returned: 0, notPassedOn: 0 };
const row = (key: string, extra: Partial<Parameters<typeof expenseJson>[0]["rows"][number]> = {}) => ({
  key,
  type: "player" as const,
  id: key.split(":")[1],
  name: key,
  detail: null,
  charged: 0,
  covered: 0,
  credited: 0,
  paid: 0,
  remaining: 0,
  reducible: 0,
  half: false,
  target: 55000,
  notInvoiced: 55000,
  ...extra,
});
const base = {
  item,
  summary,
  cash: 0,
  rows: [row("player:a"), row("player:b")],
  staff: [{ userId: "s1", name: "Jake" }],
  staffOwed: [{ userId: "s1", name: "Jake", owed: 0 }],
  shareOptions: [
    { key: "player:a", label: "Ava", guest: false, checked: true, weight: 2, fixedCents: null },
    { key: "player:g", label: "Gus", guest: true, checked: false, weight: 2, fixedCents: null },
  ],
  shareTotal: 110000,
  settle: { paidOut: 0, returned: 0, covered: 0, cost: 0, rows: [] },
  fees: 0,
  files: [{ id: "f1", url: "https://example.com/a.pdf", name: "a.pdf", type: "application/pdf" }],
  linkedGames: [{ id: "g1", opponent: "Rovers", gameDate: "2026-12-05" }],
  teamGames: [
    { id: "g1", opponent: "Rovers", gameDate: "2026-12-05" },
    { id: "g2", opponent: "United", gameDate: "2026-12-12" },
  ],
  cantGo: { games: 0, keys: [] },
  notInvoiced: 110000,
  activity: [],
};

test("new expense: regular players start ticked, guests and staff don't", () => {
  const j = newExpenseJson(
    {
      members: [
        { key: "player:a", label: "Ava", guest: false },
        { key: "player:g", label: "Gus", guest: true },
        { key: "staff:s", label: "Jake", guest: false },
      ],
      upcomingGames: [],
    },
    words,
    "2026-12-21",
    "/x"
  );
  assert.deepEqual(j.members.map((m) => m.ticked), [true, false, false]);
  assert.equal(j.categories.length, 5);
});

test("figures count people and what's not invoiced yet", () => {
  const f = expenseFigures(base, words);
  assert.equal(f[0].label, "Shares");
  assert.equal(f[0].sub, "2 people · $1,100.00 not invoiced yet");
  assert.equal(f[3].sub, "To the hotel, league or tournament");
  const settled = expenseFigures({ ...base, item: { ...item, settledAt: "2026-12-20" }, fees: 300, summary: { ...summary, returned: 4000 } }, words);
  assert.equal(settled[0].label, "Real cost");
  assert.equal(settled[3].sub, "Includes $3.00 in fees · $40.00 refunded");
});

test("settle: waits for a payout, then splits and asks to confirm a short payout", () => {
  assert.deepEqual(settleJson(base.settle, item, words), { ready: false, message: "Record what the team paid out first (Pay out). Settling splits what it really cost." });
  const s = settleJson(
    {
      paidOut: 100000,
      returned: 0,
      covered: 0,
      cost: 100000,
      rows: [
        { key: "player:a", name: "Ava", final: 50000, change: -5000 },
        { key: "player:b", name: "Ben", final: 50000, change: 0 },
      ],
    },
    item,
    words
  );
  assert.ok(s && s.ready);
  assert.equal(s.rows[0].change, "$50.00 back");
  assert.equal(s.rows[1].change, null);
  assert.equal(s.outcome, "$50.00 goes back to families. It goes on each family's next invoice; then send invoices.");
  assert.match(s.confirmPaidOut ?? "", /Only \$1,000.00 of the \$1,100.00 total/);
  assert.equal(settleJson(base.settle, { ...item, settledAt: "x" }, words), null);
});

test("match the total: only before invoicing, when the real cost differs", () => {
  const settle = { paidOut: 115000, returned: 0, covered: 0, cost: 115000, rows: [] };
  assert.equal(matchTotalJson(settle, item, words)?.button, "Make the total $1,150.00");
  assert.equal(matchTotalJson(settle, { ...item, unitCents: 55000 }, words), null);
  assert.equal(matchTotalJson({ ...settle, cost: 110000 }, item, words), null);
});

test("the page: shares while open, refunds while refundable, games marked", () => {
  const j = expenseJson(base, words, "2026-12-21", "/x");
  assert.equal(j.pricing, "$1,100.00 split, rounded up");
  assert.ok(j.shares);
  assert.equal(j.shares.options[1].guest, true);
  assert.ok(j.refundFamilies);
  assert.equal(j.contribute?.from.length, 1);
  assert.deepEqual(j.games.map((g) => g.linked), [true, false]);
  assert.equal(j.files[0].isImage, false);
  const settled = expenseJson({ ...base, item: { ...item, settledAt: "2026-12-20" } }, words, "2026-12-21", "/x");
  assert.equal(settled.shares, null);
  assert.equal(settled.refundFamilies, null);
  assert.equal(settled.settledNote?.canReopen, true);
});

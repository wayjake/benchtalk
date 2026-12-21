// New expense and one expense's page as the apps get them
// (GET /api/v1/teams/:teamId/finances/expenses[/:itemId]), with the same
// sentences as the web's page (team.money.item.tsx). Pure: tested in
// finances-expense-json.test.ts. Every amount is whole cents, named `...Cents`.

import { formatCents, type Cents } from "./money.ts";
import { CATEGORY_LABELS, ITEM_CATEGORIES, type ItemCategory, type TxnKind } from "./ledger.ts";
import { PAYMENT_METHOD_OPTIONS, canUndo } from "./finances-staff-json.ts";

type Words = { family: string; families: string; Families: string };

export const CATEGORY_OPTIONS = ITEM_CATEGORIES.map((id) => ({ id, label: CATEGORY_LABELS[id] }));

/** Who could share an expense, as the share editor lists them. */
type ShareOptionIn = { key: string; label: string; detail?: string; guest: boolean };

// ---------------------------------------------------------------- new expense

export function newExpenseJson(
  o: { members: ShareOptionIn[]; upcomingGames: { id: string; opponent: string | null; gameDate: string }[] },
  words: Words,
  today: string,
  webPath: string
) {
  return {
    today,
    intro: `What it's for, what it costs and who shares it. ${words.Families} see their share once you send invoices.`,
    detailsLabel: `Details for ${words.families}`,
    categories: CATEGORY_OPTIONS,
    defaultCategory: "tournament",
    // Every regular player to start; guests and staff only if picked
    members: o.members.map((m) => ({ key: m.key, name: m.label, detail: m.detail ?? null, guest: m.guest, ticked: m.key.startsWith("player:") && !m.guest })),
    games: o.upcomingGames,
    gamesHint: `Shows the cost on your schedule and each ${words.family}'s share on theirs.`,
    webPath,
  };
}

// ---------------------------------------------------------------- one expense

type PageIn = {
  item: {
    id: string;
    name: string;
    category: ItemCategory;
    details: string | null;
    dueDate: string | null;
    refundable: boolean;
    refundableCents: Cents | null;
    shareMode: "split" | "fixed" | null;
    totalCents: Cents | null;
    rounding: "cent" | "dollar";
    unitCents: Cents | null;
    settledAt: string | null;
  };
  summary: { charged: Cents; collected: Cents; stillOwed: Cents; passedOn: Cents; returned: Cents; notPassedOn: Cents };
  cash: Cents;
  rows: {
    key: string;
    type: "player" | "staff";
    id: string;
    name: string;
    detail: string | null;
    charged: Cents;
    covered: Cents;
    credited: Cents;
    paid: Cents;
    remaining: Cents;
    reducible: Cents;
    half: boolean;
    target: Cents;
    notInvoiced: Cents;
  }[];
  staff: { userId: string; name: string }[];
  staffOwed: { userId: string; name: string; owed: Cents }[];
  shareOptions: (ShareOptionIn & { checked: boolean; weight: number; fixedCents: Cents | null })[];
  shareTotal: Cents;
  settle: {
    paidOut: Cents;
    returned: Cents;
    covered: Cents;
    cost: Cents;
    rows: { key: string; name: string; final: Cents; change: Cents }[];
  } | null;
  fees: Cents;
  files: { id: string; url: string; name: string; type: string | null }[];
  linkedGames: { id: string; opponent: string | null; gameDate: string }[];
  teamGames: { id: string; opponent: string | null; gameDate: string }[];
  cantGo: { games: number; keys: string[] };
  notInvoiced: Cents;
  activity: { id: string; kind: TxnKind; text: string; cents: Cents; occurredOn: string; by: string | null; memo: string | null; reversed: boolean }[];
};

const plural = (n: number) => `${n} ${n === 1 ? "person" : "people"}`;

/** The four figures at the top of an expense's page. */
export function expenseFigures(p: Pick<PageIn, "item" | "summary" | "rows" | "shareTotal" | "notInvoiced" | "fees" | "settle">, words: Words) {
  const { item, summary } = p;
  const paidOutSub = [
    p.fees ? `Includes ${formatCents(p.fees)} in fees` : "To the hotel, league or tournament",
    summary.returned ? `${formatCents(summary.returned)} refunded` : "",
    p.settle?.covered ? `${formatCents(p.settle.covered)} covered` : "",
  ].filter(Boolean);
  return [
    {
      id: "shares",
      label: item.settledAt ? "Real cost" : "Shares",
      cents: item.shareMode ? p.shareTotal : summary.charged,
      sub: `${plural(p.rows.filter((r) => r.target || r.charged).length)}${p.notInvoiced ? ` · ${formatCents(p.notInvoiced)} not invoiced yet` : ""}`,
    },
    { id: "collected", label: "Collected", cents: summary.collected, sub: `Paid by ${words.families}` },
    { id: "owed", label: "Still owed", cents: summary.stillOwed, sub: "On invoices, not paid yet" },
    { id: "paidOut", label: "Paid out", cents: summary.passedOn, sub: paidOutSub.join(" · ") },
  ];
}

/** What settling would do, or why it can't yet. Null once it's settled, or for an expense that isn't split. */
export function settleJson(settle: PageIn["settle"], item: PageIn["item"], words: Words) {
  if (!settle || item.settledAt) return null;
  if (settle.paidOut === 0) return { ready: false as const, message: "Record what the team paid out first (Pay out). Settling splits what it really cost." };
  if (settle.cost < 0) return { ready: false as const, message: "More has come back than was paid out. Check the payouts and refunds in History first." };
  const back = settle.rows.filter((r) => r.change < 0).reduce((a, r) => a - r.change, 0);
  const more = settle.rows.filter((r) => r.change > 0).reduce((a, r) => a + r.change, 0);
  const outcome =
    back === 0 && more === 0
      ? "Everyone already paid exactly their share."
      : [back > 0 ? `${formatCents(back)} goes back to ${words.families}` : "", more > 0 ? `${formatCents(more)} more is owed` : ""].filter(Boolean).join(", and ") +
        `. It goes on each ${words.family}'s next invoice; then send invoices.`;
  const short = item.totalCents !== null && settle.paidOut < item.totalCents;
  return {
    ready: true as const,
    cost: `It cost the team ${formatCents(settle.cost)}${settle.returned ? ` (${formatCents(settle.paidOut)} paid out, ${formatCents(settle.returned)} refunded)` : ""}. Split by share:`,
    rows: settle.rows.map((r) => ({
      key: r.key,
      name: r.name,
      finalCents: r.final,
      change: r.change === 0 ? null : r.change < 0 ? `${formatCents(-r.change)} back` : `${formatCents(r.change)} more`,
      back: r.change < 0,
    })),
    outcome,
    // Ticked to settle when less than the total was paid out
    confirmPaidOut: short ? `Only ${formatCents(settle.paidOut)} of the ${formatCents(item.totalCents!)} total has been paid out. Tick this if that's really everything it cost.` : null,
  };
}

/** Before anyone's invoiced, a split expense whose real cost isn't its total can change the total to match. */
export function matchTotalJson(settle: PageIn["settle"], item: PageIn["item"], words: Words) {
  if (item.shareMode !== "split" || item.unitCents !== null || item.totalCents === null || !settle) return null;
  if (settle.paidOut <= 0 || settle.cost <= 0 || settle.cost === item.totalCents) return null;
  const total = item.totalCents;
  return settle.cost > total
    ? {
        title: `The team paid ${formatCents(settle.cost)}, ${formatCents(settle.cost - total)} more than the ${formatCents(total)} total.`,
        hint: `Nothing's invoiced yet, so you can raise the total and ${words.families} cover it in their share now. Otherwise settling up adds it at the end.`,
        button: `Make the total ${formatCents(settle.cost)}`,
      }
    : {
        title: `It really costs ${words.families} ${formatCents(settle.cost)}, ${formatCents(total - settle.cost)} less than the ${formatCents(total)} total.`,
        hint: `${settle.covered ? `${formatCents(settle.covered)} has been covered. ` : ""}Nothing's invoiced yet, so you can lower the total and shares now. Otherwise settling up gives it back at the end.`,
        button: `Make the total ${formatCents(settle.cost)}`,
      };
}

export function expenseJson(p: PageIn, words: Words, today: string, webPath: string) {
  const { item, summary, settle } = p;
  const settled = Boolean(item.settledAt);
  const owedStaff = p.staffOwed.filter((s) => s.owed > 0);
  return {
    today,
    id: item.id,
    name: item.name,
    category: item.category,
    categoryLabel: CATEGORY_LABELS[item.category] ?? item.category,
    details: item.details,
    dueDate: item.dueDate,
    refundable: item.refundable,
    refundableCents: item.refundableCents,
    // "$1,100.00 split, rounded up" or "Each person's own amount"
    pricing:
      item.shareMode === "split" && item.totalCents !== null
        ? `${formatCents(item.totalCents)} split${item.rounding === "dollar" ? ", rounded up" : ""}`
        : item.shareMode === "fixed"
          ? "Each person's own amount"
          : null,
    settled,
    settledNote:
      settled && settle
        ? {
            text: `It cost the team ${formatCents(settle.cost)}${settle.returned ? ` (${formatCents(settle.paidOut)} paid out, ${formatCents(settle.returned)} refunded)` : ""}, shared by everyone on it.`,
            hint: "Anything paid out or refunded from now on is shared the same way on the next invoice.",
            // Until a settle line is invoiced
            canReopen: !p.activity.some((a) => a.kind === "settle"),
          }
        : null,
    matchTotal: matchTotalJson(settle, item, words),
    figures: expenseFigures(p, words),
    people: p.rows.map((r) => ({
      type: r.type,
      id: r.id,
      name: r.name,
      detail: r.detail,
      half: r.half,
      shareCents: item.shareMode ? r.target : null,
      invoicedCents: r.charged,
      // Up (+) or down (-) on their next invoice
      nextInvoiceCents: r.notInvoiced,
      coveredCents: r.covered,
      refundedCents: r.credited,
      paidCents: r.paid,
      leftCents: r.remaining,
    })),
    history: p.activity.map((a) => ({
      txnId: a.id,
      text: a.text,
      memo: a.memo,
      occurredOn: a.occurredOn,
      by: a.by,
      amountCents: a.cents,
      reversed: a.reversed,
      canUndo: canUndo(a.kind, a.reversed),
    })),
    settle: settleJson(settle, item, words),
    shares:
      item.shareMode && !settled
        ? {
            mode: item.shareMode,
            totalCents: item.totalCents,
            rounding: item.rounding,
            unitCents: item.unitCents,
            hint: `Changes go on each ${words.family}'s next invoice.`,
            note:
              item.unitCents !== null
                ? `A full share is fixed at ${formatCents(item.unitCents)} since the first invoice, so anyone added pays the same. Settle up at the end to even it out.`
                : null,
            options: p.shareOptions.map((o) => ({
              key: o.key,
              name: o.label,
              detail: o.detail ?? null,
              guest: o.guest,
              ticked: o.checked,
              half: o.weight === 1,
              fixedCents: o.fixedCents,
            })),
            // Match RSVPs: players whose family can't make any of the expense's games
            cantGo: p.cantGo.games > 0 ? { games: p.cantGo.games, keys: p.cantGo.keys } : null,
          }
        : null,
    payOut: {
      hint: `To the hotel, league or tournament. The team holds ${formatCents(p.cash)}.`,
      suggestedCents: summary.notPassedOn > 0 ? Math.min(summary.notPassedOn, Math.max(p.cash, 0)) || null : null,
      paidFrom: [{ id: "cash", label: "Team money" }, ...p.staff.map((s) => ({ id: `staff:${s.userId}`, label: `${s.name}'s own money (the team owes them)` }))],
    },
    contribute:
      item.shareMode === "split"
        ? {
            hint: `A coach or sponsor pays part of it so ${words.families} don't, like a card fee.`,
            suggestedCents: p.fees || null,
            from: [
              ...owedStaff.map((s) => ({ id: `staff:${s.userId}`, label: `${s.name}, from the ${formatCents(s.owed)} the team owes them`, newMoney: false })),
              { id: "cash", label: "New money in (a sponsor or coach)", newMoney: true },
            ],
          }
        : null,
    refundReceived: item.refundable
      ? { hint: item.shareMode === "split" ? `Then settle up, and each ${words.family}'s part comes back to them.` : `Then refund ${words.families} below.` }
      : null,
    refundFamilies:
      item.refundable && !settled
        ? {
            title: `Refund ${words.families}`,
            memoLabel: `Note the ${words.family} sees`,
            options: p.rows.filter((r) => r.reducible > 0).map((r) => ({ key: r.key, name: r.name, invoicedCents: r.charged })),
          }
        : null,
    files: p.files.map((f) => ({ id: f.id, name: f.name, url: f.url, isImage: (f.type ?? "").startsWith("image/") })),
    games: p.teamGames.map((g) => ({ ...g, linked: p.linkedGames.some((l) => l.id === g.id) })),
    edit: {
      detailsLabel: `Details for ${words.families}`,
      // The total sets the share price, fixed once it's been invoiced
      totalEditable: item.shareMode === "split" && item.unitCents === null,
      totalCents: item.totalCents,
      roundUp: item.rounding === "dollar",
      totalLocked:
        item.shareMode === "split" && item.unitCents !== null
          ? "The total can't change once it's been invoiced. If the real cost turns out different, settling up at the end evens it out."
          : null,
    },
    categories: CATEGORY_OPTIONS,
    methods: PAYMENT_METHOD_OPTIONS,
    webPath,
  };
}

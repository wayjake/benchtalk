// The coach Finances tab and one person's money page as the apps get them
// (GET /api/v1/teams/:teamId/finances and .../finances/:memberType/:memberId),
// and the sentences the web's pages share with them. Pure: tested in
// finances-staff-json.test.ts. Every amount is whole cents, named `...Cents`.

import { formatCents, type Cents } from "./money.ts";
import { CATEGORY_LABELS, METHOD_LABELS, PAYMENT_METHODS, memberLineText, type ItemCategory, type PaymentMethod, type TxnKind } from "./ledger.ts";
import { PROVIDER_LABELS, accountLabel, type PayProvider } from "./payment-accounts.ts";

type Words = { kind: "youth" | "adult"; family: string; families: string; Families: string; parentEmail: string };

/** Ledger kinds Undo is offered on: not reversals, and not shares (change who shares the expense instead). */
export function canUndo(kind: string, reversed: boolean) {
  return !reversed && !["reversal", "charge", "adjust", "settle"].includes(kind);
}

/** Why a Venmo or Zelle payment was matched to the family it's for, or null when nothing matched it. */
export function matchHint(payment: { provider: PayProvider; matchedBy: string | null; payerName: string }, words: Pick<Words, "kind">) {
  const noteWord = payment.provider === "zelle" ? "memo" : "note";
  switch (payment.matchedBy) {
    case "invoice":
      return `Matched by the invoice number in the ${noteWord}.`;
    case "ref":
      return `Matched by the ref code in the ${noteWord}.`;
    case "payer":
      return `${payment.payerName} paid for them last time.`;
    case "name":
      return words.kind === "adult"
        ? `This player is named ${payment.payerName}. Check it's them.`
        : `A parent in this family is named ${payment.payerName}. Check it's them.`;
    default:
      return null;
  }
}

/** When nothing matched: what to do instead. */
export function unmatchedHint(provider: PayProvider, words: Pick<Words, "family">) {
  return `Nothing in the ${provider === "zelle" ? "memo" : "note"} said who it's from, so pick the ${words.family}.`;
}

/** A payment email we couldn't prove came from Venmo or the bank. */
export function unverifiedWarning(provider: PayProvider) {
  return provider === "zelle"
    ? "We couldn't confirm this email really came from your bank. Check that the money is in your account before you record it."
    : "We couldn't confirm this email really came from Venmo. Check that it's in your Venmo app before you record it.";
}

/** Whether a receipt goes out to the family picked for a payment. */
export function receiptNote(family: { staff: boolean; hasEmail: boolean } | undefined, words: Pick<Words, "family" | "parentEmail">) {
  if (!family || family.staff) return "";
  return family.hasEmail ? `The ${words.family} gets a receipt by email.` : `There's no ${words.parentEmail} on file, so no receipt goes out.`;
}

/** An invoice's state in a few words: "money back", "paid", "$20.00 left" or "due". */
export function invoiceStatus(inv: { totalCents: Cents; paid: Cents; remaining: Cents }) {
  if (inv.totalCents <= 0) return "money back";
  if (inv.remaining === 0) return "paid";
  return inv.paid > 0 ? `${formatCents(inv.remaining)} left` : "due";
}

/** "Sep 3", from an ISO day or timestamp (SQLite's "YYYY-MM-DD HH:MM:SS" is UTC). */
function shortDay(iso: string) {
  const d = new Date(/^\d{4}-\d{2}-\d{2}$/.test(iso) ? `${iso}T12:00:00Z` : iso.replace(" ", "T") + (/[zZ]|[+-]\d\d:?\d\d$/.test(iso) ? "" : "Z"));
  return d.toLocaleDateString("en-US", { month: "short", day: "numeric", timeZone: "UTC" });
}

/** A Venmo or Zelle account's state on Finances: matching payments, or not set up yet. */
export function accountStatus(lastEmailAt: string | null) {
  return lastEmailAt ? `Matching payments. Last one ${shortDay(lastEmailAt)}.` : "Set up matching payments";
}

export const PAYMENT_METHOD_OPTIONS = PAYMENT_METHODS.map((id) => ({ id, label: METHOD_LABELS[id] }));

// ---------------------------------------------------------------- the tab

type OverviewIn = {
  cash: Cents;
  totals: { owedToTeam: Cents; notInvoiced: Cents; dueBackToFamilies: Cents; owedToStaff: Cents };
  payAccounts: { id: string; provider: PayProvider; handle: string; name: string | null; lastEmailAt: string | null }[];
  items: {
    item: { id: string; name: string; category: ItemCategory; dueDate: string | null; refundable: boolean; settledAt: string | null };
    total: Cents;
    collected: Cents;
    stillOwed: Cents;
    passedOn: Cents;
    notInvoiced: Cents;
  }[];
  people: { type: "player" | "staff"; id: string; name: string; detail: string | null; balance: Cents; notInvoiced: Cents }[];
  claims: { id: string; cents: Cents; method: PaymentMethod; from: string; forNames: string[]; note: string | null; createdAt: string; hasEmail: boolean }[];
  receivedPayments: {
    id: string;
    provider: PayProvider;
    payerName: string;
    cents: Cents;
    note: string | null;
    paidOn: string | null;
    verified: boolean;
    familyKey: string | null;
    matchedBy: string | null;
    coversClaim: boolean;
    alreadyRecorded: string | null;
  }[];
  families: { key: string; name: string; staff: boolean; hasEmail: boolean }[];
  toInvoice: { families: number; totalCents: Cents };
  activity: { id: string; kind: TxnKind; text: string; cents: Cents; occurredOn: string; by: string | null; memo: string | null; reversed: boolean; receipt: { lastAt: string | null; count: number } | null }[];
};

export function financesOverviewJson(o: OverviewIn, words: Words, today: string, webPath: string) {
  const { totals } = o;
  const teamBalanceCents = o.cash - totals.owedToStaff - totals.dueBackToFamilies;
  const lessParts = [totals.owedToStaff ? `${formatCents(totals.owedToStaff)} staff fronted` : "", totals.dueBackToFamilies ? `${formatCents(totals.dueBackToFamilies)} due back to ${words.families}` : ""].filter(Boolean);
  return {
    today,
    words: { family: words.family, families: words.families, Families: words.Families, adult: words.kind === "adult" },
    summary: [
      { id: "balance", label: "Team balance", cents: teamBalanceCents, hint: lessParts.length ? `${formatCents(o.cash)} held, less ${lessParts.join(" and ")}` : "Collected, less what's been paid out" },
      {
        id: "owed",
        label: "Owed to the team",
        cents: totals.owedToTeam + totals.notInvoiced,
        hint: totals.notInvoiced ? `${formatCents(totals.notInvoiced)} not invoiced yet` : "On invoices, not paid yet",
      },
      { id: "staff", label: "Owed to staff", cents: totals.owedToStaff, hint: "Money staff fronted, to pay back" },
      { id: "dueBack", label: `Due back to ${words.families}`, cents: totals.dueBackToFamilies, hint: "Refunds and credit to pay back" },
    ],
    received: o.receivedPayments.map((v) => {
      const matched = v.familyKey ? o.families.find((f) => f.key === v.familyKey) : undefined;
      return {
        id: v.id,
        provider: v.provider,
        providerLabel: PROVIDER_LABELS[v.provider],
        payerName: v.payerName,
        amountCents: v.cents,
        note: v.note,
        paidOn: v.paidOn,
        warnings: [
          ...(v.verified ? [] : [unverifiedWarning(v.provider)]),
          ...(v.alreadyRecorded ? [`A ${formatCents(v.cents)} payment for them was already recorded on ${shortDay(v.alreadyRecorded)}. If that's this one, dismiss it here.`] : []),
        ],
        familyKey: matched ? matched.key : null,
        matchHint: matched ? matchHint(v, words) : null,
        unmatchedHint: unmatchedHint(v.provider, words),
        alsoConfirms: v.coversClaim ? "This also confirms the payment they told you about." : null,
      };
    }),
    claims: o.claims.map((c) => ({
      id: c.id,
      from: c.from,
      forNames: c.forNames,
      amountCents: c.cents,
      method: c.method,
      methodLabel: METHOD_LABELS[c.method],
      note: c.note,
      createdAt: c.createdAt,
      receiptNote: c.hasEmail ? null : `There's no ${words.parentEmail} on file for this ${words.family}.`,
    })),
    families: o.families.map((f) => ({ key: f.key, name: f.name, staff: f.staff, receiptNote: receiptNote(f, words) || null })),
    toInvoice: o.toInvoice.families > 0 ? { families: o.toInvoice.families, totalCents: o.toInvoice.totalCents } : null,
    expenses: o.items.map((s) => ({
      id: s.item.id,
      name: s.item.name,
      category: CATEGORY_LABELS[s.item.category] ?? s.item.category,
      dueDate: s.item.dueDate,
      refundable: s.item.refundable,
      settled: Boolean(s.item.settledAt),
      totalCents: s.total,
      collectedCents: s.collected,
      stillOwedCents: s.stillOwed + Math.max(0, s.notInvoiced),
      paidOutCents: s.passedOn,
      notInvoicedCents: s.notInvoiced,
    })),
    people: o.people.map((p) => ({
      type: p.type,
      id: p.id,
      name: p.name,
      detail: p.detail,
      // What they owe (> 0) or are owed (< 0), counting shares not invoiced yet
      balanceCents: p.balance + p.notInvoiced,
      notInvoiced: p.notInvoiced !== 0,
    })),
    activity: o.activity.map((a) => ({
      id: a.id,
      text: a.text,
      memo: a.memo,
      occurredOn: a.occurredOn,
      by: a.by,
      amountCents: a.cents,
      reversed: a.reversed,
      canUndo: canUndo(a.kind, a.reversed),
      receipt: a.receipt,
    })),
    payAccounts: o.payAccounts.map((a) => ({ id: a.id, provider: a.provider, providerLabel: PROVIDER_LABELS[a.provider], label: accountLabel(a), name: a.name, status: accountStatus(a.lastEmailAt) })),
    methods: PAYMENT_METHOD_OPTIONS,
    webPath,
  };
}

// ---------------------------------------------------------------- one person

type MemberIn = {
  member: { type: "player" | "staff"; id: string };
  name: string;
  detail: string | null;
  onTeam: boolean;
  hasEmail: boolean;
  cash: Cents;
  statement: {
    balance: Cents;
    owed: Cents;
    dueBack: Cents;
    unapplied: Cents;
    items: { itemId: string; charged: Cents; covered: Cents; credited: Cents; paid: Cents; remaining: Cents }[];
  };
  items: { id: string; name: string }[];
  history: { txnId: string; kind: TxnKind; cents: Cents; itemName: string | null; fundName: string | null; method: PaymentMethod | null; payerName: string | null; memo: string | null; occurredOn: string; reversed: boolean }[];
  receipts: Record<string, { lastAt: string | null; count: number }>;
  siblings: { key: string; label: string; owed: Cents }[];
  family: { key: string; name: string; size: number } | null;
  preview: { totalCents: Cents; lines: { label: string; who: string; cents: Cents }[] } | null;
  invoices: { id: string; number: number; issuedAt: string; totalCents: Cents; paid: Cents; remaining: Cents; payPath?: string | null }[];
  codes: { userId: string; name: string; code: string }[];
};

export function financesMemberJson(m: MemberIn, words: Words, today: string, origin: string, webPath: string) {
  const isStaff = m.member.type === "staff";
  const itemName = new Map(m.items.map((i) => [i.id, i.name]));
  return {
    today,
    type: m.member.type,
    id: m.member.id,
    name: m.name,
    detail: m.detail,
    about: isStaff ? "Their own share, and money they fronted for the team." : words.kind === "adult" ? null : "Everything here is this player's family's.",
    balanceCents: m.statement.balance,
    owedCents: m.statement.owed,
    dueBackCents: m.statement.dueBack,
    shares: m.statement.items.map((s) => ({
      expenseId: s.itemId,
      name: itemName.get(s.itemId) ?? "An expense",
      invoicedCents: s.charged,
      coveredOrBackCents: s.covered + s.credited,
      paidCents: s.paid,
      leftCents: s.remaining,
    })),
    credit:
      m.statement.unapplied > 0
        ? `${formatCents(m.statement.unapplied)} ${isStaff ? "the team owes them." : "in credit: it pays toward their next invoice, or you can pay it back."}`
        : null,
    history: m.history.map((h) => ({
      txnId: h.txnId,
      text: memberLineText(h) + (h.payerName ? ` · from ${h.payerName}` : ""),
      memo: h.memo,
      occurredOn: h.occurredOn,
      amountCents: h.cents,
      reversed: h.reversed,
      canUndo: canUndo(h.kind, h.reversed),
      // Receipts go to a family, for their payments
      receipt: !isStaff && h.kind === "payment" && !h.reversed ? m.receipts[h.txnId] ?? { lastAt: null, count: 0 } : null,
    })),
    // Recording a payment: it's also for the siblings ticked, and can email a receipt
    payment: {
      title: isStaff ? "Record money they paid in" : "Record a payment",
      suggestedCents: m.statement.owed || null,
      siblings: m.siblings.map((s) => ({ key: s.key, name: s.label, owedCents: s.owed, ticked: s.owed > 0 })),
      receipt: isStaff ? null : { possible: m.hasEmail, note: m.hasEmail ? null : `There's no ${words.parentEmail} on file for this ${words.family}.` },
    },
    payBack:
      m.statement.dueBack > 0
        ? {
            title: isStaff ? "Pay them back" : "Pay back their credit",
            hint: `${formatCents(m.statement.dueBack)} owed to them. The team holds ${formatCents(m.cash)}.`,
            suggestedCents: Math.min(m.statement.dueBack, Math.max(m.cash, 0)) || m.statement.dueBack,
            memoLabel: `Note the ${words.family} sees`,
          }
        : null,
    invoices: m.family
      ? {
          familyName: m.family.size > 1 ? m.family.name : null,
          notInvoiced: m.preview
            ? { totalCents: m.preview.totalCents, lines: m.preview.lines.map((l) => ({ label: l.label, who: m.family!.size > 1 ? l.who.split(" ")[0] : null, cents: l.cents })) }
            : null,
          sent: m.invoices.map((inv) => ({
            id: inv.id,
            number: inv.number,
            issuedOn: inv.issuedAt.slice(0, 10),
            totalCents: inv.totalCents,
            status: invoiceStatus(inv),
            payUrl: inv.payPath ? `${origin}${inv.payPath}` : null,
          })),
        }
      : null,
    codes: m.codes.map((c) => ({ name: c.name, code: c.code })),
    methods: PAYMENT_METHOD_OPTIONS,
    webPath,
  };
}

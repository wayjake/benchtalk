// A family's Finances as the native apps get it (GET /api/v1/family/finances),
// and the words the web's family Finances page shares with it. Pure: only
// whitelisted fields leave. Never a payment's memo or payer, an invoice's pay
// link or family key, or funds (off since 2026-11-27).
//
// Every amount is whole cents, named `...Cents`. History `amountCents` is
// positive when it adds to what the family owes, negative when it takes away.

import { formatCents, type Cents } from "./money.ts";
import { METHOD_LABELS, PAYMENT_METHODS, memberLineText, type PaymentMethod, type TxnKind } from "./ledger.ts";
import { accountLabel, venmoPayLink, type PayProvider } from "./payment-accounts.ts";
import { refundableFootnote, refundableLineText, refundableTotal } from "./invoice-email.ts";

type ItemIn = {
  id: string;
  name: string;
  details: string | null;
  dueDate: string | null;
  refundable: boolean;
  refundableCents: Cents | null;
  totalCents: Cents | null;
};

type HistoryIn = {
  txnId: string;
  playerId: string;
  kind: TxnKind;
  cents: Cents;
  itemName: string | null;
  fundName: string | null;
  memo: string | null;
  method: PaymentMethod | null;
  paidByYou: boolean;
  occurredOn: string;
  reversed: boolean;
};

type InvoiceIn = {
  id: string;
  number: number;
  issuedAt: string;
  totalCents: Cents;
  paid: Cents;
  remaining: Cents;
  lines: { label: string; cents: Cents; refundableCents: Cents; playerId: string | null; itemId: string | null }[];
};

export type FamilyTeamMoneyIn = {
  teamId: string;
  teamName: string;
  payAccounts: { id: string; provider: PayProvider; handle: string; name: string | null }[];
  refCode: string;
  kids: {
    playerId: string;
    name: string;
    statement: { items: { itemId: string; charged: Cents; covered: Cents; credited: Cents; remaining: Cents }[] };
  }[];
  items: ItemIn[];
  history: HistoryIn[];
  pending: { id: string; cents: Cents; method: PaymentMethod; createdAt: string }[];
  owed: Cents;
  dueBack: Cents;
  invoices: InvoiceIn[];
};

// The note a family puts on a payment, so the coach's forwarded emails match it
export function payNote(teamName: string, refCode: string) {
  return `${teamName} · ref ${refCode}`;
}

// A line on the family's history: payments say who paid, never a memo
export function familyLineText(h: Pick<HistoryIn, "kind" | "itemName" | "fundName" | "method" | "paidByYou">) {
  if (h.kind === "payment") return (h.paidByYou ? "You paid" : "Payment received") + (h.method ? ` · ${METHOD_LABELS[h.method]}` : "");
  return memberLineText(h);
}

// Under a share of an expense that can come back
export function shareRefundableText(item: Pick<ItemIn, "refundable" | "refundableCents" | "totalCents">) {
  if (!item.refundable) return null;
  const part =
    item.refundableCents && item.totalCents
      ? `${formatCents(item.refundableCents)} of the ${formatCents(item.totalCents)} total can come back.`
      : item.refundableCents
        ? `${formatCents(item.refundableCents)} of it can come back.`
        : "Some or all of it can come back.";
  return `${part} Whatever does is shared out when the coach settles up.`;
}

export type InvoiceStatus = "moneyBack" | "paid" | "partPaid" | "due";

export function invoiceStatus(inv: Pick<InvoiceIn, "totalCents" | "paid" | "remaining">): { status: InvoiceStatus; label: string } {
  if (inv.totalCents <= 0) return { status: "moneyBack", label: "Money back" };
  if (inv.remaining === 0) return { status: "paid", label: "Paid" };
  if (inv.paid > 0) return { status: "partPaid", label: `${formatCents(inv.remaining)} left` };
  return { status: "due", label: "Due" };
}

// What a share's badges say: paid, covered, or what's left
export function shareStatus(s: { charged: Cents; covered: Cents; remaining: Cents }) {
  if (s.remaining === 0) return { status: s.covered >= s.charged ? ("covered" as const) : ("paid" as const), label: s.covered >= s.charged ? "Covered by the team" : "Paid" };
  return { status: "owed" as const, label: `${formatCents(s.remaining)} left` };
}

export function familyFinancesJson(teams: FamilyTeamMoneyIn[]) {
  return {
    multipleTeams: teams.length > 1,
    // What "I sent a payment" offers, in the web's order
    methods: PAYMENT_METHODS.map((id) => ({ id, label: METHOD_LABELS[id] })),
    teams: teams.map((t) => {
      const firstName = new Map(t.kids.map((k) => [k.playerId, k.name.split(" ")[0]]));
      const severalKids = t.kids.length > 1;
      const kidName = (playerId: string | null) => (severalKids && playerId ? firstName.get(playerId) ?? null : null);
      const note = payNote(t.teamName, t.refCode);
      const pendingCents = t.pending.reduce((sum, p) => sum + p.cents, 0);
      const itemById = new Map(t.items.map((i) => [i.id, i]));
      const history = t.history.filter((h) => !h.reversed && h.kind !== "reversal");
      return {
        teamId: t.teamId,
        teamName: t.teamName,
        owedCents: t.owed,
        dueBackCents: t.dueBack,
        nothingYet: t.history.length === 0 && t.pending.length === 0 && t.invoices.length === 0,
        pay: {
          // Put this in the Venmo note or Zelle memo
          note,
          accounts: t.payAccounts.map((a) => ({
            id: a.id,
            provider: a.provider,
            handle: a.handle,
            name: a.name,
            label: accountLabel(a),
            // Venmo only: opens Venmo with the amount and note filled in
            payUrl: a.provider === "venmo" && t.owed > 0 ? venmoPayLink(a.handle, t.owed, note) : null,
          })),
        },
        pending: t.pending.map((p) => ({ id: p.id, amountCents: p.cents, method: p.method, methodLabel: METHOD_LABELS[p.method], createdAt: p.createdAt })),
        // "I sent a payment": only while something is owed beyond what they've already said they sent
        claim: t.owed > pendingCents ? { suggestedCents: t.owed - pendingCents, method: t.payAccounts[0]?.provider ?? "venmo" } : null,
        invoices: t.invoices.map((inv) => ({
          id: inv.id,
          number: inv.number,
          issuedOn: inv.issuedAt.slice(0, 10),
          totalCents: inv.totalCents,
          paidCents: inv.paid,
          remainingCents: inv.remaining,
          ...invoiceStatus(inv),
          lines: inv.lines.map((l, i) => ({
            id: `${inv.id}:${i}`,
            label: l.label,
            amountCents: l.cents,
            refundableText: l.refundableCents > 0 ? refundableLineText(l.refundableCents) : null,
          })),
          footnote: refundableTotal(inv.lines) > 0 ? refundableFootnote(refundableTotal(inv.lines)) : null,
        })),
        shares: t.kids.flatMap((k) =>
          k.statement.items.map((s) => {
            const item = itemById.get(s.itemId);
            return {
              id: `${k.playerId}:${s.itemId}`,
              itemName: item?.name ?? "Team costs",
              details: item?.details ?? null,
              kidName: kidName(k.playerId),
              chargedCents: s.charged,
              remainingCents: s.remaining,
              coveredCents: s.covered,
              refundedCents: s.credited,
              ...shareStatus(s),
              dueDate: s.remaining > 0 ? item?.dueDate ?? null : null,
              refundableText: item ? shareRefundableText(item) : null,
            };
          })
        ),
        // Newest first
        history: history.map((h, i) => ({
          id: `${h.txnId}:${h.playerId}:${i}`,
          text: familyLineText(h),
          memo: h.kind === "payment" ? null : h.memo,
          kidName: kidName(h.playerId),
          occurredOn: h.occurredOn,
          amountCents: h.cents,
        })),
      };
    }),
  };
}

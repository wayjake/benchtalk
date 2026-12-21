// The coach Finances tab and one person's money page, shared by the web
// (team.money.tsx, team.money.member.tsx) and the apps
// (/api/v1/teams/:teamId/finances...), so both read and write the books the
// same way. Actions throw FormError or LedgerError with a message to show,
// and can return { message, warn } (a receipt that went out, or didn't).

import { and, eq } from "drizzle-orm";
import { db, ledgerClaims, ledgerFunds } from "~/db";
import { teamWords } from "~/utils/team-words";
import type { TeamKind } from "~/utils/team-words";
import {
  LedgerError,
  activityNames,
  describeBook,
  fundBalances,
  getItems,
  getMembers,
  guardianCodes,
  loadBook,
  memberKey,
  parsePlayerIds,
  pendingClaims,
  postTxn,
  recordPayment,
  reverseTxn,
  summarizeItems,
} from "~/utils/ledger.server";
import { FormError, readCents, readClientKey, readDate, readId, readMembers, readMethod, readText, type FormLike } from "~/utils/ledger-forms.server";
import { FULL_SHARE, METHOD_LABELS, refundLines, reimburseLines, type Member } from "~/utils/ledger";
import { formatCents, parseCents, sumCents } from "~/utils/money";
import { todayISO } from "~/utils/dates";
import { parseId } from "~/utils/ids";
import { siblingIds } from "~/utils/tasks.core";
import {
  familyEmails,
  familyFor,
  familyMembersFromKey,
  getShares,
  invoicePreview,
  pendingShareChanges,
  resendInvoice,
  saveShares,
  sendInvoices,
  shareTotals,
  teamFamilies,
  teamInvoices,
} from "~/utils/billing.server";
import {
  addPayAccount,
  dismissReceivedPayment,
  payAccountsLastEmail,
  pendingClaimIdsCoveredByEmails,
  pendingReceivedPayments,
  recordReceivedPayment,
  teamPayAccounts,
} from "~/utils/payment-accounts.server";
import { PROVIDER_LABELS, isPayProvider } from "~/utils/payment-accounts";
import { afterPayment, receiptMessage, receiptsByTxn, sendReceiptNow } from "~/utils/receipts.server";

type Team = { id: string; kind: TeamKind | null };
type Actor = { id: string; name: string | null; email: string };

/** A JSON body read like a form: strings, numbers and booleans as text, arrays for getAll. */
export function jsonForm(body: Record<string, unknown>): FormLike {
  const text = (v: unknown) => (v === true ? "1" : v === false ? "" : v === null || v === undefined ? null : String(v));
  return {
    get: (name) => (Array.isArray(body[name]) ? null : text(body[name])),
    getAll: (name) => (Array.isArray(body[name]) ? (body[name] as unknown[]).map(text) : body[name] === undefined ? [] : [text(body[name])]),
  };
}

// ---------------------------------------------------------------- the tab

export async function financesOverview(team: Team) {
  const [book, items, allClaims, receivedRows, families, accounts] = await Promise.all([
    loadBook(team.id),
    getItems(team.id),
    pendingClaims(team.id),
    pendingReceivedPayments(team.id),
    teamFamilies(db, team.id),
    teamPayAccounts(team.id),
  ]);
  // A family's "I sent a payment" that a Venmo or Zelle email shows arrived:
  // recording that payment confirms it, so it isn't listed twice
  const covered = await pendingClaimIdsCoveredByEmails(team.id, receivedRows);
  const lastEmail = await payAccountsLastEmail(accounts);
  const claims = allClaims.filter((c) => !covered.includes(c.id));
  const familyName = new Map(families.map((f) => [f.key, f.name]));
  const members = await getMembers(team.id, book);
  const held = fundBalances(book);
  const names = await activityNames(team.id, book, members, items);
  const activity = describeBook(book, names).reverse().slice(0, 30);
  // Family payments in the list can have their receipt sent (again)
  const familyPayments = new Set(book.filter((t) => t.kind === "payment" && t.lines.some((l) => l.account.type === "player")).map((t) => t.id));
  const receipts = await receiptsByTxn(team.id, activity.filter((a) => familyPayments.has(a.id)).map((a) => a.id));
  const playerName = new Map(members.filter((m) => m.member.type === "player").map((m) => [m.member.id, m.name]));

  // Shares not invoiced yet still count as owed, marked as such
  const pending = await pendingShareChanges(db, team.id);
  const pendingByItem = new Map(pending.map((p) => [p.item.id, sumCents(p.changes.map((c) => c.cents))]));
  const pendingByMember = new Map<string, number>();
  for (const p of pending) for (const c of p.changes) pendingByMember.set(memberKey(c.member), (pendingByMember.get(memberKey(c.member)) ?? 0) + c.cents);
  const players = members.filter((m) => m.member.type === "player");
  const staff = members.filter((m) => m.member.type === "staff");
  return {
    payAccounts: accounts.map((a) => ({ id: a.id, provider: a.provider, handle: a.handle, name: a.name, lastEmailAt: lastEmail[a.id] ?? null })),
    cash: held.cash,
    totals: {
      owedToTeam: sumCents(members.map((m) => m.statement.owed)),
      notInvoiced: sumCents([...pendingByMember.values()].filter((c) => c > 0)),
      dueBackToFamilies: sumCents(players.map((m) => m.statement.dueBack)),
      owedToStaff: sumCents(staff.map((m) => m.statement.dueBack)),
    },
    items: await shareTotals(team.id).then((totals) =>
      summarizeItems(book, items, members).map((s) => ({
        ...s,
        total: s.item.shareMode === "split" ? s.item.totalCents ?? 0 : totals.get(s.item.id) ?? s.charged,
        notInvoiced: pendingByItem.get(s.item.id) ?? 0,
      }))
    ),
    people: members
      .filter((m) => m.onTeam || m.statement.balance !== 0)
      .map((m) => ({
        key: memberKey(m.member),
        type: m.member.type,
        id: m.member.id,
        name: m.name,
        detail: m.detail,
        balance: m.statement.balance,
        notInvoiced: pendingByMember.get(memberKey(m.member)) ?? 0,
      })),
    claims: await Promise.all(
      claims.map(async (c) => ({ ...c, forNames: c.playerIds.map((id) => playerName.get(id) ?? "a player"), hasEmail: (await familyEmails(team.id, c.playerIds)).length > 0 }))
    ),
    receivedPayments: receivedRows.map((v) => ({
      id: v.id,
      provider: v.provider,
      payerName: v.payerName,
      cents: v.cents,
      note: v.note,
      paidOn: v.paidOn,
      sentTo: v.sentTo,
      verified: v.verified,
      familyKey: v.familyKey && familyName.has(v.familyKey) ? v.familyKey : null,
      matchedBy: v.matchedBy,
      coversClaim: allClaims.some((c) => covered.includes(c.id) && v.familyKey && familyMembersFromKey(v.familyKey).some((m) => c.playerIds.includes(m.id)) && c.cents === v.cents),
      alreadyRecorded: alreadyRecordedOn(book, v),
    })),
    // Whether a receipt can go out: only to a family with a parent email
    families: await Promise.all(
      families.map(async (f) => {
        const isStaff = f.key.startsWith("staff:");
        const kids = f.members.filter((m) => m.type === "player").map((m) => m.id);
        return { key: f.key, name: f.name, staff: isStaff, hasEmail: !isStaff && (await familyEmails(team.id, kids)).length > 0 };
      })
    ),
    toInvoice: await invoicePreview(team.id).then((p) => ({ families: p.drafts.length, totalCents: p.totalCents })),
    activity: activity.map((a) => ({ ...a, receipt: familyPayments.has(a.id) && !a.reversed ? receipts[a.id] ?? { lastAt: null, count: 0 } : null })),
  };
}

// A payment someone recorded by hand that looks like this Venmo or Zelle one: same
// amount, same family, within a few days. Shown as a warning, never decided for them.
function alreadyRecordedOn(book: Awaited<ReturnType<typeof loadBook>>, v: { familyKey: string | null; cents: number; paidOn: string | null }) {
  if (!v.familyKey) return null;
  const ids = new Set(familyMembersFromKey(v.familyKey).map((m) => m.id));
  const day = (d: string) => new Date(`${d}T12:00:00Z`).getTime();
  const paid = v.paidOn ?? todayISO();
  const hit = book.find(
    (t) =>
      t.kind === "payment" &&
      !t.reversed &&
      !t.clientKey.startsWith("venmo:") &&
      !t.clientKey.startsWith("zelle:") &&
      Math.abs(day(t.occurredOn) - day(paid)) <= 3 * 86400000 &&
      t.lines.some((l) => l.account.type === "cash" && l.cents === v.cents) &&
      t.lines.some((l) => (l.account.type === "player" || l.account.type === "staff") && l.account.id && ids.has(l.account.id))
  );
  return hit ? hit.occurredOn : null;
}

export const OVERVIEW_ACTIONS = ["addAccount", "confirmClaim", "recordReceived", "sendReceipt", "dismissReceived", "dismissClaim", "reverse"] as const;

export async function financesOverviewAction(team: Team, user: Actor, intent: unknown, form: FormLike, origin: string): Promise<unknown> {
  switch (intent) {
    case "addAccount": {
      const provider = form.get("provider");
      if (!isPayProvider(provider)) throw new FormError("Pick Venmo or Zelle");
      await addPayAccount(team.id, provider, String(form.get("handle") ?? ""), String(form.get("name") ?? ""), user.id);
      return;
    }
    case "confirmClaim": {
      const claimId = readId(form, "claimId");
      const [claim] = await db.select().from(ledgerClaims).where(and(eq(ledgerClaims.id, claimId), eq(ledgerClaims.teamId, team.id))).limit(1);
      if (!claim || claim.status !== "pending") throw new LedgerError("Someone already handled that payment");
      const playerIds = parsePlayerIds(claim.playerIds);
      const method = readMethod(form);
      const posted = await recordPayment({
        teamId: team.id,
        members: playerIds.map((id) => ({ type: "player" as const, id })),
        cents: readCents(form, "cents", "what arrived"),
        method,
        occurredOn: readDate(form),
        payerUserId: claim.userId,
        createdBy: user.id,
        clientKey: readClientKey(form),
        claimId: claim.id,
        memo: claim.note,
      });
      const receipt = await afterPayment({
        teamId: team.id,
        ...posted,
        by: user,
        receipt: form.get("receipt") === "1",
        origin,
        how: `${method === "other" ? "a payment" : `a ${METHOD_LABELS[method].toLowerCase()} payment`} the ${teamWords(team.kind).family} said they sent`,
      });
      return receiptMessage(receipt);
    }
    case "recordReceived": {
      // A payment from a forwarded Venmo or Zelle email always emails the family a receipt
      const { provider, ...posted } = await recordReceivedPayment(team.id, readId(form, "paymentId"), String(form.get("familyKey") ?? ""), user.id);
      return receiptMessage(await afterPayment({ teamId: team.id, ...posted, by: user, receipt: true, origin, how: `a ${PROVIDER_LABELS[provider]} payment` }));
    }
    case "sendReceipt":
      return sendReceiptNow(team.id, readId(form, "txnId"), user.id, origin);
    case "dismissReceived":
      await dismissReceivedPayment(team.id, readId(form, "paymentId"), user.id);
      return;
    case "dismissClaim": {
      const claimId = readId(form, "claimId");
      await db
        .update(ledgerClaims)
        .set({ status: "dismissed", resolvedBy: user.id, resolvedAt: new Date().toISOString() })
        .where(and(eq(ledgerClaims.id, claimId), eq(ledgerClaims.teamId, team.id), eq(ledgerClaims.status, "pending")));
      return;
    }
    case "reverse":
      await reverseTxn(team.id, readId(form, "txnId"), user.id, readClientKey(form));
      return;
    default:
      throw new FormError("Unknown action");
  }
}

// ---------------------------------------------------------------- one person

/** `player` or `staff` and their id, or null. */
export function readMember(type: string | undefined, id: string | undefined): Member | null {
  const parsed = parseId(id);
  return (type === "player" || type === "staff") && parsed ? { type, id: parsed } : null;
}

async function loadMember(teamId: string, member: Member) {
  const [book, items] = await Promise.all([loadBook(teamId), getItems(teamId)]);
  const members = await getMembers(teamId, book);
  const me = members.find((m) => memberKey(m.member) === memberKey(member));
  return me ? { book, items, members, me } : null;
}

/** One player's family or staff member's money, or null when they aren't on the books. */
export async function financesMember(team: Team, member: Member) {
  const loaded = await loadMember(team.id, member);
  if (!loaded) return null;
  const { book, items, members, me } = loaded;
  // Only to name old fund lines; funds are off for now
  const funds = await db.select({ id: ledgerFunds.id, name: ledgerFunds.name }).from(ledgerFunds).where(eq(ledgerFunds.teamId, team.id));
  const held = fundBalances(book);
  const siblings =
    member.type === "player"
      ? [...(await siblingIds(db, team.id, [member.id]))]
          .filter((id) => id !== member.id)
          .map((id) => members.find((m) => m.member.type === "player" && m.member.id === id))
          .filter((m): m is NonNullable<typeof m> => Boolean(m))
          .map((m) => ({ key: memberKey(m.member), label: m.name, owed: m.statement.balance }))
      : [];
  const itemName = new Map(items.map((i) => [i.id, i.name]));
  const fundName = new Map(funds.map((f) => [f.id, f.name]));
  const history = book
    .flatMap((t) =>
      t.lines
        .filter((l) => l.account.type === member.type && l.account.id === member.id)
        .map((l) => ({
          txnId: t.id,
          kind: t.kind,
          cents: l.cents,
          itemName: t.itemId ? itemName.get(t.itemId) ?? null : null,
          fundName: t.fundId ? fundName.get(t.fundId) ?? null : null,
          method: t.method,
          payerName: t.payerName,
          memo: t.memo,
          occurredOn: t.occurredOn,
          reversed: t.reversed,
        }))
    )
    .reverse();
  // This family's invoices, and what their next one would hold
  const family = await familyFor(team.id, member);
  const preview = family ? (await invoicePreview(team.id)).drafts.find((d) => d.familyKey === family.key) ?? null : null;
  const familyKeys = new Set(family?.members.map(memberKey) ?? [memberKey(member)]);
  const invoices = (await teamInvoices(team.id)).filter(
    (inv) => (family && inv.familyKey === family.key) || inv.lines.some((l) => l.playerId && familyKeys.has(`player:${l.playerId}`))
  );
  // Receipts go to the family's parents' emails, for their payments only
  const paymentIds = history.filter((h) => h.kind === "payment").map((h) => h.txnId);
  const receipts = member.type === "player" ? await receiptsByTxn(team.id, paymentIds) : {};
  const hasEmail =
    member.type === "player" && (await familyEmails(team.id, family?.members.filter((m) => m.type === "player").map((m) => m.id) ?? [member.id])).length > 0;
  return {
    receipts,
    hasEmail,
    family: family ? { key: family.key, name: family.name, size: family.members.length } : null,
    preview,
    invoices,
    member,
    name: me.name,
    detail: me.detail,
    onTeam: me.onTeam,
    statement: me.statement,
    items: items.map((i) => ({ id: i.id, name: i.name, dueDate: i.dueDate, shareMode: i.shareMode, settledAt: i.settledAt })),
    history,
    siblings,
    codes: member.type === "player" ? await guardianCodes(team.id, member.id) : [],
    cash: held.cash,
  };
}

export const MEMBER_ACTIONS = ["payment", "sendReceipt", "payBack", "share", "sendFamily", "resendInvoice", "reverse"] as const;

export async function financesMemberAction(team: Team, user: Actor, member: Member, intent: unknown, form: FormLike, origin: string): Promise<unknown> {
  const clientKey = readClientKey(form);
  const loaded = await loadMember(team.id, member);
  if (!loaded) throw new LedgerError("They're not on this team's books");
  const { me, items } = loaded;
  switch (intent) {
    case "payment": {
      // This member, plus any siblings ticked on the form
      const others = member.type === "player" ? readMembers(form, "sibling").filter((m) => m.type === "player" && m.id !== member.id) : [];
      const method = readMethod(form);
      const posted = await recordPayment({
        teamId: team.id,
        members: [member, ...others],
        cents: readCents(form, "cents"),
        method,
        occurredOn: readDate(form),
        payerName: readText(form, "payerName", 100),
        memo: readText(form, "memo"),
        createdBy: user.id,
        clientKey,
      });
      const receipt = await afterPayment({
        teamId: team.id,
        ...posted,
        by: user,
        receipt: member.type === "player" && form.get("receipt") === "1",
        origin,
        how: method === "other" ? "a payment" : `a ${METHOD_LABELS[method].toLowerCase()} payment`,
      });
      return receiptMessage(receipt);
    }
    case "sendReceipt":
      return sendReceiptNow(team.id, readId(form, "txnId"), user.id, origin);
    case "payBack": {
      const cents = readCents(form, "cents");
      if (cents > me.statement.dueBack) throw new FormError(`They're only owed ${formatCents(me.statement.dueBack)}.`);
      await postTxn({
        teamId: team.id,
        kind: member.type === "staff" ? "reimburse" : "refund",
        lines: member.type === "staff" ? reimburseLines(member.id, cents) : refundLines(member, cents),
        method: readMethod(form),
        occurredOn: readDate(form),
        memo: readText(form, "memo"),
        createdBy: user.id,
        clientKey,
      });
      return;
    }
    case "share": {
      // Adds them to an expense (or changes their share); it goes on their next invoice
      if (!me.onTeam) throw new LedgerError("They're not on the team any more");
      const itemId = readId(form, "itemId");
      const item = items.find((i) => i.id === itemId);
      if (!item?.shareMode) throw new LedgerError("Pick an expense");
      const current = (await getShares(db, team.id, [itemId])).map((s) => s.spec).filter((s) => memberKey(s.member) !== memberKey(member));
      const fixedRaw = String(form.get("amount") ?? "").trim();
      const fixedCents = item.shareMode === "fixed" ? parseCents(fixedRaw) : null;
      if (item.shareMode === "fixed" && (fixedCents === null || fixedCents < 0)) throw new FormError("Enter their amount in dollars, like 49 or 49.50");
      const weight = form.get("weight") === "1" ? 1 : FULL_SHARE;
      await saveShares(team.id, itemId, [...current, { member, weight, fixedCents }]);
      return;
    }
    case "sendFamily": {
      const family = await familyFor(team.id, member);
      if (!family) throw new LedgerError("They're not on this team any more");
      const sent = await sendInvoices(team.id, user.id, clientKey.slice(0, 60), origin, [family.key]);
      if (sent.length === 0) throw new LedgerError("There's nothing new to invoice for them");
      return;
    }
    case "resendInvoice":
      await resendInvoice(team.id, String(form.get("invoiceId") ?? ""), user.id, origin);
      return;
    case "reverse":
      await reverseTxn(team.id, readId(form, "txnId"), user.id, clientKey);
      return;
    default:
      throw new FormError("Unknown action");
  }
}

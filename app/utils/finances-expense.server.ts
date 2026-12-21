// New expense and one expense's page, shared by the web
// (team.money.items-new.tsx, team.money.item.tsx) and the apps
// (/api/v1/teams/:teamId/finances/expenses[/:itemId]), so both read and write
// the books the same way. Actions throw FormError or LedgerError with a
// message to show.

import { and, asc, eq, gte, sql } from "drizzle-orm";
import { db, games as gamesTable, ledgerItems } from "~/db";
import { getTeamStaff } from "~/utils/team-access.server";
import {
  activityNames,
  describeBook,
  fundBalances,
  getItem,
  getItems,
  getMembers,
  loadBook,
  memberKey,
  postTxn,
  reverseTxn,
  summarizeItems,
} from "~/utils/ledger.server";
import {
  FormError,
  parseMember,
  readCents,
  readClientKey,
  readDate,
  readId,
  readMembers,
  readMethod,
  readOptionalCents,
  readRefundable,
  readShares,
  readText,
  type FormLike,
} from "~/utils/ledger-forms.server";
import {
  FULL_SHARE,
  ITEM_CATEGORIES,
  LedgerError,
  contributionLines,
  creditLines,
  expenseLines,
  maxReducible,
  vendorRefundLines,
  type ItemCategory,
  type Member,
  type Share,
} from "~/utils/ledger";
import { allocate, formatCents, type Cents } from "~/utils/money";
import { todayISO } from "~/utils/dates";
import { parseIds } from "~/utils/ids";
import {
  cantGoToExpense,
  deleteExpenseFile,
  expenseTargets,
  getExpenseFiles,
  getExpenseGames,
  reopenExpense,
  saveExpenseGames,
  saveShares,
  settleExpense,
  settlePreview,
} from "~/utils/billing.server";

type Actor = { id: string };

const readCategory = (form: FormLike, fallback: ItemCategory): ItemCategory => {
  const raw = String(form.get("category") ?? fallback);
  return (ITEM_CATEGORIES as readonly string[]).includes(raw) ? (raw as ItemCategory) : fallback;
};
const readDay = (form: FormLike, name: string) => {
  const value = String(form.get(name) ?? "");
  return /^\d{4}-\d{2}-\d{2}$/.test(value) ? value : null;
};

// ---------------------------------------------------------------- new expense

/** Who can share a new expense, and the games it could be for. */
export async function newExpenseOptions(teamId: string) {
  const book = await loadBook(teamId);
  const members = (await getMembers(teamId, book)).filter((m) => m.onTeam);
  return {
    members: members.map((m) => ({ key: memberKey(m.member), label: m.name, detail: m.detail ?? undefined, guest: m.guest })),
    upcomingGames: await db
      .select({ id: gamesTable.id, opponent: gamesTable.opponent, gameDate: gamesTable.gameDate })
      .from(gamesTable)
      .where(and(eq(gamesTable.teamId, teamId), gte(gamesTable.gameDate, todayISO())))
      .orderBy(asc(gamesTable.gameDate), asc(gamesTable.gameTime)),
  };
}

/** Makes the expense with who shares it and the games it's for. Returns its id. */
export async function createExpense(teamId: string, user: Actor, form: FormLike): Promise<string> {
  const name = readText(form, "name", 120);
  if (!name) throw new FormError("Give it a name, like “Surf Cup hotel”");
  const category = readCategory(form, "other");
  const mode = form.get("mode") === "fixed" ? "fixed" : "split";
  const totalCents = mode === "split" ? readCents(form, "total", "the total") : null;
  const shares = readShares(form, mode);
  if (shares.length === 0) throw new FormError("Pick who shares it");

  // A double submit: the same person made the same expense a moment ago
  const [recent] = await db
    .select({ id: ledgerItems.id })
    .from(ledgerItems)
    .where(and(eq(ledgerItems.teamId, teamId), eq(ledgerItems.name, name), eq(ledgerItems.createdBy, user.id), sql`${ledgerItems.createdAt} > datetime('now', '-30 seconds')`))
    .limit(1);
  if (recent) return recent.id;

  const [item] = await db
    .insert(ledgerItems)
    .values({
      teamId,
      name,
      category,
      details: readText(form, "details", 1000),
      ...readRefundable(form, totalCents),
      dueDate: readDay(form, "dueDate"),
      shareMode: mode,
      totalCents,
      rounding: form.get("rounding") === "dollar" ? "dollar" : "cent",
      createdBy: user.id,
    })
    .returning({ id: ledgerItems.id });
  try {
    await saveShares(teamId, item.id, shares);
    await saveExpenseGames(teamId, item.id, parseIds(form.getAll("gameId")));
  } catch (e) {
    // Nothing points at it yet, so take it back out
    await db.delete(ledgerItems).where(and(eq(ledgerItems.id, item.id), eq(ledgerItems.teamId, teamId)));
    throw e;
  }
  return item.id;
}

// ---------------------------------------------------------------- one expense

async function load(teamId: string, itemId: string | null) {
  const item = itemId ? await getItem(teamId, itemId) : null;
  if (!item) return null;
  const [book, items] = await Promise.all([loadBook(teamId), getItems(teamId)]);
  const members = await getMembers(teamId, book);
  return { item, book, items, members };
}

/** Everything on an expense's page, or null when it isn't this team's. */
export async function expensePage(teamId: string, itemId: string | null) {
  const loaded = await load(teamId, itemId);
  if (!loaded) return null;
  const { item, book, items, members } = loaded;
  const held = fundBalances(book);
  const staff = await getTeamStaff(teamId);
  const names = await activityNames(teamId, book, members, items);
  const [summary] = summarizeItems(book, [item], members);

  const { shares, targets } = await expenseTargets(teamId, item);
  const shareOf = new Map(shares.map((s) => [memberKey(s.member), s]));
  const targetOf = new Map(targets.map((t) => [memberKey(t.member), t.cents]));

  // Everyone who shares it, plus anyone with money on it from before
  const rows = members
    .map((m) => ({ m, s: m.statement.items.find((i) => i.itemId === item.id), key: memberKey(m.member) }))
    .filter((r) => shareOf.has(r.key) || (r.s && (r.s.charged || r.s.covered || r.s.credited)))
    .map(({ m, s, key }) => ({
      key,
      type: m.member.type,
      id: m.member.id,
      name: m.name,
      detail: m.detail,
      charged: s?.charged ?? 0,
      covered: s?.covered ?? 0,
      credited: s?.credited ?? 0,
      paid: s?.paid ?? 0,
      remaining: s?.remaining ?? 0,
      reducible: maxReducible(s),
      half: shareOf.get(key)?.weight === 1,
      target: targetOf.get(key) ?? 0,
      // Their share less what's been invoiced: goes on the next invoice
      notInvoiced: item.shareMode ? (targetOf.get(key) ?? 0) - (s?.charged ?? 0) + (item.settledAt ? s?.credited ?? 0 : 0) : 0,
    }));
  const onTeam = members.filter((m) => m.onTeam);
  const nameOf = new Map(members.map((m) => [memberKey(m.member), m.name]));
  const settle =
    item.shareMode === "split"
      ? await settlePreview(teamId, item).then((p) => ({
          ...p,
          rows: p.rows.map((r) => ({ ...r, key: memberKey(r.member), name: nameOf.get(memberKey(r.member)) ?? "Someone" })),
        }))
      : null;

  return {
    item,
    summary,
    cash: held.cash,
    rows,
    staff: staff.map((s) => ({ userId: s.userId, name: s.name || s.email.split("@")[0] })),
    staffOwed: staff.map((s) => ({
      userId: s.userId,
      name: s.name || s.email.split("@")[0],
      owed: members.find((m) => m.member.type === "staff" && m.member.id === s.userId)?.statement.dueBack ?? 0,
    })),
    shareOptions: onTeam.map((m) => {
      const key = memberKey(m.member);
      const share = shareOf.get(key);
      return { key, label: m.name, detail: m.detail ?? undefined, checked: Boolean(share), weight: share?.weight ?? FULL_SHARE, fixedCents: share?.fixedCents ?? null, guest: m.guest };
    }),
    shareTotal: targets.reduce((a, t) => a + t.cents, 0),
    settle,
    // Service and card fees in what was paid out
    fees: book.filter((t) => t.itemId === item.id && t.kind === "expense" && !t.reversed).reduce((a, t) => a + (t.feeCents ?? 0), 0),
    files: await getExpenseFiles(teamId, item.id),
    linkedGames: await getExpenseGames(teamId, item.id),
    teamGames: await db
      .select({ id: gamesTable.id, opponent: gamesTable.opponent, gameDate: gamesTable.gameDate })
      .from(gamesTable)
      .where(eq(gamesTable.teamId, teamId))
      .orderBy(gamesTable.gameDate),
    cantGo: await cantGoToExpense(teamId, item.id).then((c) => ({ games: c.games, keys: c.playerIds.map((id) => `player:${id}`) })),
    notInvoiced: rows.reduce((a, r) => a + r.notInvoiced, 0),
    activity: describeBook(book.filter((t) => t.itemId === item.id), names).reverse(),
  };
}

// Amounts per member from a form: "rest" (what's left on the item), "each" (one
// amount each) or "split" (a total split by what each was charged)
function sharesFromForm(form: FormLike, members: Member[], perMember: Map<string, { remaining: Cents; charged: Cents; reducible: Cents }>): Share[] {
  const mode = String(form.get("mode") ?? "each");
  if (members.length === 0) throw new FormError("Pick at least one person");
  const info = (m: Member) => perMember.get(memberKey(m)) ?? { remaining: 0, charged: 0, reducible: 0 };
  let shares: Share[];
  if (mode === "rest") {
    shares = members.map((m) => ({ member: m, cents: info(m).remaining }));
  } else if (mode === "split") {
    const total = readCents(form, "cents");
    const weights = members.map((m) => info(m).charged);
    if (weights.every((w) => w === 0)) throw new FormError("None of them were charged for this");
    const split = allocate(total, weights);
    shares = members.map((m, i) => ({ member: m, cents: split[i] }));
  } else {
    const cents = readCents(form, "cents");
    shares = members.map((m) => ({ member: m, cents }));
  }
  shares = shares.filter((s) => s.cents > 0);
  if (shares.length === 0) throw new FormError("There's nothing left to cover for them");
  return shares;
}

export const EXPENSE_ACTIONS = ["edit", "shares", "settle", "contribute", "matchTotal", "deleteFile", "reopen", "games", "credit", "expense", "vendorRefund", "reverse"] as const;

/** One of the expense page's actions. Throws FormError or LedgerError with a message to show. */
export async function expenseAction(teamId: string, user: Actor, itemId: string | null, intent: unknown, form: FormLike): Promise<void> {
  const clientKey = readClientKey(form);
  const loaded = await load(teamId, itemId);
  if (!loaded) throw new LedgerError("That expense isn't on this team");
  const { item, members } = loaded;
  const perMember = new Map(
    members.map((m) => {
      const s = m.statement.items.find((i) => i.itemId === item.id);
      return [memberKey(m.member), { remaining: s?.remaining ?? 0, charged: s?.charged ?? 0, reducible: maxReducible(s) }];
    })
  );
  const capCheck = (shares: Share[], verb: string) => {
    for (const s of shares) {
      const cap = perMember.get(memberKey(s.member))?.reducible ?? 0;
      if (s.cents > cap) {
        const name = members.find((m) => memberKey(m.member) === memberKey(s.member))?.name ?? "Someone";
        throw new FormError(`${name} can only have ${formatCents(cap)} more ${verb}: that's what's left of their invoiced share.`);
      }
    }
  };

  switch (intent) {
    case "edit": {
      const name = readText(form, "name", 120);
      if (!name) throw new FormError("Give it a name");
      // The total and rounding set the share price, which is fixed once it's been invoiced
      const pricing =
        item.shareMode === "split" && item.unitCents === null
          ? { totalCents: readCents(form, "total", "the total"), rounding: form.get("rounding") === "dollar" ? ("dollar" as const) : ("cent" as const) }
          : {};
      await db
        .update(ledgerItems)
        .set({
          name,
          category: readCategory(form, item.category),
          details: readText(form, "details", 1000),
          dueDate: readDay(form, "dueDate"),
          ...readRefundable(form, "totalCents" in pricing ? pricing.totalCents! : item.totalCents),
          ...pricing,
          updatedAt: new Date().toISOString(),
        })
        .where(and(eq(ledgerItems.id, item.id), eq(ledgerItems.teamId, teamId)));
      return;
    }
    case "shares": {
      if (!item.shareMode) throw new LedgerError("This expense was made before shares, so it can't be edited this way");
      await saveShares(teamId, item.id, readShares(form, item.shareMode));
      return;
    }
    case "settle": {
      const cost = await settlePreview(teamId, item);
      if (cost.paidOut === 0) throw new FormError("Record what the team paid out first (Pay out). Settling splits what it really cost.");
      if (item.totalCents !== null && cost.paidOut < item.totalCents && form.get("confirmPaidOut") !== "1") {
        throw new FormError(`Only ${formatCents(cost.paidOut)} of the ${formatCents(item.totalCents)} total has been paid out. Record the rest first, or tick the box if that's really all it cost.`);
      }
      await settleExpense(teamId, item.id, user.id);
      return;
    }
    case "contribute": {
      // A coach or sponsor pays part of the cost so families don't (a card fee the coach covers)
      const cents = readCents(form, "cents");
      const fromRaw = parseMember(String(form.get("from") ?? ""));
      const from = fromRaw?.type === "staff" ? ({ type: "staff", userId: fromRaw.id } as const) : ({ type: "cash" } as const);
      if (from.type === "staff") {
        const owed = members.find((m) => m.member.type === "staff" && m.member.id === from.userId)?.statement.dueBack ?? 0;
        if (cents > owed) {
          throw new FormError(
            owed > 0
              ? `The team only owes them ${formatCents(owed)}. For more, choose new money they're putting in.`
              : "The team doesn't owe them anything to put toward it. Choose new money they're putting in."
          );
        }
      }
      await postTxn({
        teamId,
        kind: "donation",
        itemId: item.id,
        lines: contributionLines(item.id, cents, from),
        method: from.type === "cash" ? readMethod(form) : null,
        payerName: from.type === "cash" ? readText(form, "payerName", 100) : null,
        occurredOn: readDate(form),
        memo: readText(form, "memo"),
        createdBy: user.id,
        clientKey,
      });
      return;
    }
    case "matchTotal": {
      // The real cost differs from the total (a card fee paid, or covered) before anyone's invoiced: bill the real cost
      if (item.shareMode !== "split" || item.unitCents !== null) throw new LedgerError("The total can't change once it's been invoiced. Settling up evens it out.");
      const { cost } = await settlePreview(teamId, item);
      if (cost <= 0) throw new LedgerError("Nothing has been paid out yet");
      if (cost === item.totalCents) return;
      await db.update(ledgerItems).set({ totalCents: cost, updatedAt: new Date().toISOString() }).where(and(eq(ledgerItems.id, item.id), eq(ledgerItems.teamId, teamId)));
      return;
    }
    case "deleteFile":
      await deleteExpenseFile(teamId, item.id, String(form.get("fileId") ?? ""));
      return;
    case "reopen":
      await reopenExpense(teamId, item.id);
      return;
    case "games":
      await saveExpenseGames(teamId, item.id, parseIds(form.getAll("gameId")));
      return;
    case "credit": {
      if (item.settledAt) throw new LedgerError("This expense is settled, so refunds are worked out for you. Record the refund received instead.");
      if (!item.refundable) throw new LedgerError("This expense isn't refundable, so there's nothing to refund.");
      const shares = sharesFromForm(form, readMembers(form), perMember);
      capCheck(shares, "back");
      await postTxn({ teamId, kind: "credit", itemId: item.id, lines: creditLines(item.id, shares), createdBy: user.id, clientKey, memo: readText(form, "memo") });
      return;
    }
    case "expense": {
      const staffMember = parseMember(String(form.get("paidBy") ?? "cash"));
      const paidBy = staffMember?.type === "staff" ? ({ type: "staff", userId: staffMember.id } as const) : ({ type: "cash" } as const);
      const cents = readCents(form, "cents");
      const feeCents = readOptionalCents(form, "feeCents");
      if (feeCents !== null && (feeCents < 0 || feeCents >= cents)) throw new FormError("The fee is part of the amount, so it has to be less than it");
      await postTxn({
        teamId,
        kind: "expense",
        itemId: item.id,
        lines: expenseLines({ type: "item", itemId: item.id }, cents, paidBy),
        feeCents,
        method: readMethod(form),
        occurredOn: readDate(form),
        memo: readText(form, "memo"),
        createdBy: user.id,
        clientKey,
      });
      return;
    }
    case "vendorRefund": {
      const cents = readCents(form, "cents");
      const { paidOut, returned } = await settlePreview(teamId, item);
      if (cents > paidOut - returned) {
        throw new FormError(
          paidOut === 0
            ? "Record what the team paid out first, then the refund that came back."
            : `Only ${formatCents(paidOut - returned)} more could come back: that's what's been paid out, less refunds already in.`
        );
      }
      await postTxn({
        teamId,
        kind: "vendor_refund",
        itemId: item.id,
        lines: vendorRefundLines(item.id, cents),
        method: readMethod(form),
        occurredOn: readDate(form),
        memo: readText(form, "memo"),
        createdBy: user.id,
        clientKey,
      });
      return;
    }
    case "reverse":
      await reverseTxn(teamId, readId(form, "txnId"), user.id, clientKey);
      return;
    default:
      throw new FormError("Unknown action");
  }
}

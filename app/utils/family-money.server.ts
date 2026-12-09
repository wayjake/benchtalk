import { getFamilyMoney, createClaim, teamCodeFor } from "~/utils/ledger.server";
import { familyInvoices } from "~/utils/billing.server";
import { alertStaff } from "~/utils/staff-alerts.server";
import { METHOD_LABELS, type PaymentMethod } from "~/utils/ledger";
import { formatCents } from "~/utils/money";
import { teamPath } from "~/utils/team-path";

// A family's Finances and "I sent a payment", shared by the web's family
// Finances page and /api/v1/family/finances.

type Kid = { playerId: string; name: string; teamId: string; teamName: string };

// Every team the family has kids on: balances, shares, history and the
// invoices with their own kids' lines
export async function familyMoneyWithInvoices(userId: string, kids: Kid[]) {
  const money = await getFamilyMoney(userId, kids);
  return Promise.all(
    money.map(async (t) => ({ ...t, invoices: await familyInvoices(t.teamId, kids.filter((k) => k.teamId === t.teamId).map((k) => k.playerId)) }))
  );
}

// The family says they sent money. It's for their kids on that team who owe
// something (all of them when none do), waits for staff to confirm it, and
// alerts the staff. A retried send with the same clientKey makes one claim.
export async function sendFamilyClaim(
  user: { id: string; name: string | null; email: string },
  teamId: string,
  kidsOnTeam: Kid[],
  input: { cents: number; method: PaymentMethod; note: string | null; clientKey: string }
) {
  const [money] = await getFamilyMoney(user.id, kidsOnTeam);
  const owing = money?.kids.filter((k) => k.statement.owed > 0).map((k) => k.playerId) ?? [];
  const playerIds = owing.length ? owing : kidsOnTeam.map((k) => k.playerId);
  const claimId = await createClaim({ teamId, userId: user.id, playerIds, cents: input.cents, method: input.method, note: input.note, clientKey: input.clientKey });
  const who = user.name || user.email.split("@")[0];
  await alertStaff(teamId, "payments", {
    title: `${who} sent ${formatCents(input.cents)}`,
    body: `On ${METHOD_LABELS[input.method]}. Confirm it once it arrives.`,
    emailText: `${who} says they sent ${formatCents(input.cents)} on ${METHOD_LABELS[input.method]}. Once it's in your account, confirm it from Payments to confirm on the team's Finances page.`,
    url: teamPath(await teamCodeFor(teamId), "finances"),
    tag: `ledger-claim-${teamId}`,
    emailKey: `claim-${claimId}`,
  });
  return claimId;
}

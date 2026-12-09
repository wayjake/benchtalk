import type { Route } from "./+types/family.money";
import { data } from "react-router";
import { useState } from "react";
import { requireParent, requireParentOnTeam } from "~/utils/family.server";
import { withdrawClaim, type FamilyTeamMoney } from "~/utils/ledger.server";
import type { InvoiceView } from "~/utils/billing.server";
import { FormError, newFormKey, readCents, readClientKey, readId, readMethod, readText, runLedgerAction } from "~/utils/ledger-forms.server";
import { METHOD_LABELS, type PaymentMethod } from "~/utils/ledger";
import { formatCents } from "~/utils/money";
import { Amount, InvoiceCard, LedgerForm, MethodField, MoneyField, TextField } from "~/components/money";
import { familyLineText, payNote, shareRefundableText } from "~/utils/family-finances";
import { familyMoneyWithInvoices, sendFamilyClaim } from "~/utils/family-money.server";
import { Badge, Card, buttonClass, cx } from "~/components/ui";
import { CheckCircle, HourglassMedium } from "@phosphor-icons/react";
import { PayOptions } from "~/components/PayOptions";
import { parseId } from "~/utils/ids";

export function meta() {
  return [{ title: "Finances - BenchTalk" }];
}

export async function loader({ request }: Route.LoaderArgs) {
  const { user, kids } = await requireParent(request);
  const teams = await familyMoneyWithInvoices(user.id, kids);
  return data({ teams, formKey: newFormKey(), multipleTeams: teams.length > 1 });
}

export async function action({ request }: Route.ActionArgs) {
  const formData = await request.formData();
  const intent = formData.get("_action");

  if (intent === "claim") {
    const teamId = parseId(formData.get("teamId"));
    if (!teamId) throw new Response("Team not found", { status: 404 });
    const { user, kidsOnTeam } = await requireParentOnTeam(request, teamId);
    return runLedgerAction(async () => {
      await sendFamilyClaim(user, teamId, kidsOnTeam, {
        cents: readCents(formData, "cents", "how much you sent"),
        method: readMethod(formData),
        note: readText(formData, "note", 300),
        clientKey: readClientKey(formData),
      });
    });
  }

  if (intent === "withdraw") {
    const { user } = await requireParent(request);
    return runLedgerAction(async () => {
      await withdrawClaim(user.id, readId(formData, "claimId"));
    });
  }

  return runLedgerAction(async () => {
    throw new FormError("Unknown action");
  });
}

export default function FamilyMoney({ loaderData }: Route.ComponentProps) {
  const { teams, formKey, multipleTeams } = loaderData;

  return (
    <div className="space-y-8 pt-6 pb-8 sm:pt-8">
      <div>
        <h1 className="font-display text-3xl font-bold tracking-tight">Finances</h1>
        <p className="mt-1 text-muted">What you owe the team, what you've paid, and anything coming back to you.</p>
      </div>

      {teams.map((t) => (
        <TeamMoney key={t.teamId} money={t} formKey={formKey} showTeam={multipleTeams} />
      ))}
    </div>
  );
}

function TeamMoney({ money, formKey, showTeam }: { money: FamilyTeamMoney & { invoices: InvoiceView[] }; formKey: string; showTeam: boolean }) {
  const [telling, setTelling] = useState(false);
  const note = payNote(money.teamName, money.refCode);
  const nothingYet = money.history.length === 0 && money.pending.length === 0 && money.invoices.length === 0;
  // Only while something is still owed beyond what they've already said they sent
  const pendingCents = money.pending.reduce((sum, p) => sum + p.cents, 0);
  const canTell = money.owed > pendingCents;

  return (
    <section className="space-y-4">
      {showTeam && <h2 className="font-display text-xl font-bold">{money.teamName}</h2>}

      <Card className="p-5">
        {nothingYet ? (
          <p className="text-muted">Nothing to pay yet. When the coach sends an invoice, it shows up here.</p>
        ) : money.owed > 0 ? (
          <>
            <p className="text-sm text-muted">You owe</p>
            <p className="font-display text-4xl font-bold"><Amount cents={money.owed} /></p>
            <PayOptions
              accounts={money.payAccounts}
              cents={money.owed}
              note={note}
              fallback="Pay the coach the way they asked (cash, check, Venmo or Zelle), then tell them below."
            />
          </>
        ) : money.dueBack > 0 ? (
          <>
            <p className="text-sm text-muted">The team owes you</p>
            <p className="font-display text-4xl font-bold text-success"><Amount cents={money.dueBack} /></p>
            <p className="mt-1 text-sm text-muted">The coach pays it back, or it counts toward your next invoice.</p>
          </>
        ) : (
          <p className="flex items-center gap-2 font-semibold text-success">
            <CheckCircle size={22} weight="fill" />
            You're all paid up.
          </p>
        )}

        {money.pending.map((p) => (
          <PendingClaim key={p.id} claim={p} />
        ))}

        {canTell && (
          <div className="mt-4 border-t border-line pt-4">
            {telling ? (
              <LedgerForm intent="claim" formKey={formKey} submitLabel="Tell the coach" onDone={() => setTelling(false)}>
                <input type="hidden" name="teamId" value={money.teamId} />
                <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
                  <MoneyField name="cents" id={`claim-${money.teamId}`} label="How much you sent" defaultCents={money.owed - pendingCents || null} />
                  <MethodField defaultValue={money.payAccounts[0]?.provider ?? "venmo"} />
                </div>
                <TextField name="note" label="Anything the coach should know" placeholder="Sent from my husband's account" />
              </LedgerForm>
            ) : (
              <button type="button" onClick={() => setTelling(true)} className={buttonClass({ variant: "secondary" })}>
                I sent a payment
              </button>
            )}
          </div>
        )}
      </Card>

      {money.invoices.length > 0 && (
        <section>
          <h3 className="mb-2 font-semibold">Invoices</h3>
          <ul className="space-y-3">
            {money.invoices.map((inv) => (
              <InvoiceCard key={inv.id} inv={inv} />
            ))}
          </ul>
        </section>
      )}

      {money.kids.some((k) => k.statement.items.length > 0) && (
        <Card>
          <h3 className="px-5 pt-4 font-semibold">Your shares</h3>
          <ul className="divide-y divide-line">
            {money.kids.flatMap((k) =>
              k.statement.items.map((s) => {
                const item = money.items.find((i) => i.id === s.itemId);
                return (
                  <li key={`${k.playerId}-${s.itemId}`} className="px-5 py-3.5">
                    <div className="flex items-baseline justify-between gap-3">
                      <p className="min-w-0 font-semibold">
                        <span className="font-normal text-muted">Your share of </span>
                        {item?.name}
                        {money.kids.length > 1 && <span className="ml-1.5 font-normal text-muted">{k.name.split(" ")[0]}</span>}
                      </p>
                      <Amount cents={s.charged} className="shrink-0 font-semibold" />
                    </div>
                    {item?.details && <p className="mt-0.5 text-sm text-muted">{item.details}</p>}
                    {item && shareRefundableText(item) && <p className="mt-0.5 text-sm text-muted">{shareRefundableText(item)}</p>}
                    <p className="mt-1.5 flex flex-wrap items-center gap-1.5 text-sm">
                      {s.remaining === 0 ? (
                        <Badge tone="success">{s.covered >= s.charged ? "Covered by the team" : "Paid"}</Badge>
                      ) : (
                        <Badge tone="danger">{formatCents(s.remaining)} left</Badge>
                      )}
                      {s.covered > 0 && s.covered < s.charged && <Badge>{formatCents(s.covered)} covered by the team</Badge>}
                      {s.credited > 0 && <Badge tone="primary">{formatCents(s.credited)} refunded</Badge>}
                      {item?.dueDate && s.remaining > 0 && <span className="text-muted">Due {item.dueDate}</span>}
                    </p>
                  </li>
                );
              })
            )}
          </ul>
        </Card>
      )}

      {money.history.length > 0 && (
        <details className="group">
          <summary className="tap cursor-pointer list-none text-sm font-semibold text-primary [&::-webkit-details-marker]:hidden">
            <span className="group-open:hidden">Show history</span>
            <span className="hidden group-open:inline">Hide history</span>
          </summary>
          <Card className="mt-3">
            <ul className="divide-y divide-line">
              {money.history.filter((h) => !h.reversed && h.kind !== "reversal").map((h, i) => (
                <li key={`${h.txnId}-${h.playerId}-${i}`} className="flex items-baseline justify-between gap-3 px-5 py-3 text-sm">
                  <span className="min-w-0">
                    {familyLineText(h)}
                    {money.kids.length > 1 && <span className="text-muted"> · {money.kids.find((k) => k.playerId === h.playerId)?.name.split(" ")[0]}</span>}
                    {h.memo && h.kind !== "payment" && <span className="block text-muted">{h.memo}</span>}
                    <span className="block text-xs text-muted">{h.occurredOn}</span>
                  </span>
                  <span className={cx("shrink-0 font-semibold tabular", h.cents < 0 && "text-success")}>
                    {h.cents < 0 ? "−" : ""}
                    {formatCents(Math.abs(h.cents))}
                  </span>
                </li>
              ))}
            </ul>
          </Card>
        </details>
      )}
    </section>
  );
}

function PendingClaim({ claim }: { claim: { id: string; cents: number; method: PaymentMethod } }) {
  return (
    <div className="mt-4 flex flex-wrap items-center gap-x-3 gap-y-2 rounded-xl bg-warning-soft px-4 py-3 text-sm">
      <HourglassMedium size={18} className="shrink-0 text-warning" />
      <p className="min-w-0 flex-1">
        You sent <Amount cents={claim.cents} className="font-semibold" /> on {METHOD_LABELS[claim.method]}. Waiting for the coach to confirm it arrived.
      </p>
      <LedgerForm intent="withdraw" formKey={`withdraw-${claim.id}`} submitLabel="Cancel" variant="secondary" className="space-y-0">
        <input type="hidden" name="claimId" value={claim.id} />
      </LedgerForm>
    </div>
  );
}

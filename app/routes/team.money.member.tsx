import { useTeamWords } from "~/hooks/useTeamWords";
import type { Route } from "./+types/team.money.member";
import { Link, data } from "react-router";
import { getUser } from "~/utils/auth.server";
import { requireTeamAccess } from "~/utils/team-access.server";
import { newFormKey, runLedgerAction } from "~/utils/ledger-forms.server";
import { FULL_SHARE, type Member } from "~/utils/ledger";
import { appOrigin } from "~/utils/receipts.server";
import { resendInvoice } from "~/utils/billing.server";
import { useState } from "react";
import { formatCents } from "~/utils/money";
import { todayISO } from "~/utils/dates";
import { ActionPanel, Amount, Balance, DateField, LedgerForm, MemberChecklist, MethodField, MoneyField, ReceiptButton, ReceiptCheckbox, RefundableFootnote, RefundableLine, TextField, UndoButton, memberLineText } from "~/components/money";
import { Badge, Card, Page, PageHeader, cx, hintClass, inputClass, labelClass } from "~/components/ui";
import { ArrowBendUpLeft, HandCoins, Plus } from "@phosphor-icons/react";
import { teamIdFromCode } from "~/utils/team-access.server";
import { teamPath } from "~/utils/team-path";

import { financesMember, financesMemberAction, readMember } from "~/utils/finances-staff.server";

export function meta({ data }: Route.MetaArgs) {
  return [{ title: `${data?.name ?? "Finances"} - Finances - BenchTalk` }];
}

function memberFrom(params: { memberType?: string; memberId?: string }): Member {
  const member = readMember(params.memberType, params.memberId);
  if (!member) throw new Response("Not found", { status: 404 });
  return member;
}

export async function loader({ request, params }: Route.LoaderArgs) {
  const user = await getUser(request);
  const { team } = await requireTeamAccess((await teamIdFromCode(params.teamCode)), user.id);
  const page = await financesMember(team, memberFrom(params));
  if (!page) throw new Response("Not found", { status: 404 });
  return data({ teamId: team.id, teamCode: team.code, formKey: newFormKey(), today: todayISO(), ...page });
}

export async function action({ request, params }: Route.ActionArgs) {
  const user = await getUser(request);
  const { team } = await requireTeamAccess((await teamIdFromCode(params.teamCode)), user.id);
  const member = memberFrom(params);
  const formData = await request.formData();
  return runLedgerAction(() => financesMemberAction(team, user, member, formData.get("_action"), formData, appOrigin(request)));
}

export default function MemberMoney({ loaderData }: Route.ComponentProps) {
  const w = useTeamWords();
  const { teamCode, member, name, detail, onTeam, statement, items, history, siblings, codes, cash, formKey, today, family, preview, invoices, receipts, hasEmail } = loaderData;
  const base = teamPath(teamCode, "finances");
  const itemName = new Map(items.map((i) => [i.id, i.name]));
  const isStaff = member.type === "staff";

  return (
    <Page>
      <PageHeader
        back={{ to: base, label: "Finances" }}
        title={name}
        description={
          <span className="flex flex-wrap items-center gap-2">
            {detail && <Badge>{detail}</Badge>}
            {!isStaff && w.kind !== "adult" && "Everything here is this player's family's."}
            {isStaff && "Their own share, and money they fronted for the team."}
          </span>
        }
        actions={<span className="text-lg"><Balance cents={statement.balance} /></span>}
      />

      <div className="grid grid-cols-1 gap-8 lg:grid-cols-[minmax(0,1fr)_24rem]">
        <div className="min-w-0 space-y-8">
          {statement.items.length > 0 && (
            <Card className="overflow-hidden">
              <table className="w-full text-sm">
                <thead>
                  <tr className="border-b border-line text-left text-xs text-muted">
                    <th scope="col" className="px-4 py-3 font-semibold">For</th>
                    <th scope="col" className="px-3 py-3 text-right font-semibold">Invoiced</th>
                    <th scope="col" className="hidden px-3 py-3 text-right font-semibold sm:table-cell">Covered or back</th>
                    <th scope="col" className="px-3 py-3 text-right font-semibold">Paid</th>
                    <th scope="col" className="px-4 py-3 text-right font-semibold">Left</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-line">
                  {statement.items.map((s) => (
                    <tr key={s.itemId}>
                      <td className="px-4 py-2.5">
                        <Link to={`${base}/items/${s.itemId}`} className="font-medium hover:text-primary">{itemName.get(s.itemId)}</Link>
                      </td>
                      <td className="px-3 py-2.5 text-right"><Amount cents={s.charged} /></td>
                      <td className="hidden px-3 py-2.5 text-right text-muted sm:table-cell">{s.covered + s.credited ? <Amount cents={s.covered + s.credited} /> : "–"}</td>
                      <td className="px-3 py-2.5 text-right">{s.paid ? <Amount cents={s.paid} /> : "–"}</td>
                      <td className={cx("px-4 py-2.5 text-right font-semibold", s.remaining ? "text-danger" : "text-success")}>{s.remaining ? <Amount cents={s.remaining} /> : "Done"}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
              {statement.unapplied > 0 && (
                <p className="border-t border-line px-4 py-3 text-sm text-muted">
                  <Amount cents={statement.unapplied} className="font-semibold text-success" /> {isStaff ? "the team owes them." : "in credit: it pays toward their next invoice, or you can pay it back."}
                </p>
              )}
            </Card>
          )}

          <section>
            <h2 className="mb-3 font-semibold">History</h2>
            {history.length === 0 ? (
              <p className="text-sm text-muted">Nothing yet.</p>
            ) : (
              <Card>
                <ul className="divide-y divide-line">
                  {history.map((h, i) => (
                    <li key={`${h.txnId}-${i}`} className={cx("flex flex-wrap items-baseline gap-x-3 gap-y-1 px-4 py-3 text-sm", h.reversed && "text-muted line-through decoration-1")}>
                      <span className="min-w-0 flex-1">
                        {memberLineText(h)}
                        {h.payerName && <span className="text-muted"> · from {h.payerName}</span>}
                        {h.memo && <span className="block text-muted">{h.memo}</span>}
                        <span className="block text-xs text-muted">{h.occurredOn}</span>
                      </span>
                      <span className={cx("font-semibold tabular", h.cents > 0 ? "" : "text-success")}>
                        {h.cents > 0 ? "" : "−"}{formatCents(Math.abs(h.cents))}
                      </span>
                      {!isStaff && h.kind === "payment" && !h.reversed && <ReceiptButton txnId={h.txnId} formKey={formKey} sent={receipts[h.txnId] ?? null} />}
                      {!h.reversed && !["reversal", "charge", "adjust", "settle"].includes(h.kind) && <UndoButton txnId={h.txnId} formKey={formKey} />}
                    </li>
                  ))}
                </ul>
              </Card>
            )}
          </section>

          {codes.length > 0 && (
            <section>
              <h2 className="mb-1 font-semibold">Venmo note codes</h2>
              <p className="mb-3 text-sm text-muted">When this {w.family} pays from the app, their Venmo note carries their code, so you can tell whose payment it is.</p>
              <ul className="flex flex-wrap gap-2">
                {codes.map((c) => (
                  <li key={c.userId} className="rounded-lg bg-surface-2 px-3 py-1.5 text-sm">
                    {c.name}: <span className="font-mono font-semibold">{c.code}</span>
                  </li>
                ))}
              </ul>
            </section>
          )}
        </div>

        <aside className="space-y-3">
          <FamilyInvoices family={family} preview={preview} invoices={invoices} formKey={formKey} />

          <ActionPanel title={isStaff ? "Record money they paid in" : "Record a payment"} hint="Venmo, cash or a check that reached the team." icon={<HandCoins size={18} />} defaultOpen={statement.owed > 0}>
            <LedgerForm intent="payment" formKey={formKey} submitLabel="Record payment">
              <MoneyField name="cents" label="Amount" defaultCents={statement.owed || null} />
              <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
                <MethodField />
                <DateField today={today} />
              </div>
              {siblings.length > 0 && (
                <div>
                  <p className={labelClass}>Also for</p>
                  <MemberChecklist name="sibling" options={siblings.map((s) => ({ key: s.key, label: s.label, detail: s.owed > 0 ? <Amount cents={s.owed} /> : "Settled" }))} defaultChecked={(o) => (siblings.find((s) => s.key === o.key)?.owed ?? 0) > 0} />
                  <p className={hintClass}>Brothers and sisters listed under the same email. It pays each one's balance in turn.</p>
                </div>
              )}
              <TextField name="payerName" label="Paid by someone else" placeholder="Grandma, a sponsor…" />
              <TextField name="memo" label="Note for staff" />
              {!isStaff && <ReceiptCheckbox disabledReason={hasEmail ? null : `There's no ${w.parentEmail} on file for this ${w.family}.`} />}
            </LedgerForm>
          </ActionPanel>

          {statement.dueBack > 0 && (
              <ActionPanel title={isStaff ? "Pay them back" : "Pay back their credit"} hint={`${formatCents(statement.dueBack)} owed to them. The team holds ${formatCents(cash)}.`} icon={<ArrowBendUpLeft size={18} />} defaultOpen>
                <LedgerForm intent="payBack" formKey={formKey} submitLabel="Record it">
                  <MoneyField name="cents" label="Amount" defaultCents={Math.min(statement.dueBack, Math.max(cash, 0)) || statement.dueBack} />
                  <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
                    <MethodField />
                    <DateField today={today} />
                  </div>
                  <TextField name="memo" label={`Note the ${w.family} sees`} />
                </LedgerForm>
              </ActionPanel>
          )}

          {onTeam && items.some((i) => i.shareMode && !i.settledAt) && (
            <ActionPanel title="Add to an expense" hint="It goes on their next invoice." icon={<Plus size={18} />}>
              <LedgerForm intent="share" formKey={formKey} submitLabel="Add them">
                <div>
                  <label htmlFor="itemId" className={labelClass}>Expense</label>
                  <select id="itemId" name="itemId" className={inputClass}>
                    {items.filter((i) => i.shareMode && !i.settledAt).map((i) => (
                      <option key={i.id} value={i.id}>{i.name}{i.shareMode === "fixed" ? " (their own amount)" : ""}</option>
                    ))}
                  </select>
                </div>
                <div>
                  <label htmlFor="weight" className={labelClass}>Share</label>
                  <select id="weight" name="weight" defaultValue={FULL_SHARE} className={inputClass}>
                    <option value={FULL_SHARE}>Full share</option>
                    <option value={1}>Half share</option>
                  </select>
                  <p className={hintClass}>For a split expense. Someone added after the first invoice pays the same share as everyone else.</p>
                </div>
                <MoneyField name="amount" label="Their amount" required={false} hint="For an expense where everyone owes their own amount, like merch." />
              </LedgerForm>
            </ActionPanel>
          )}
        </aside>
      </div>
    </Page>
  );
}

type LoaderData = Route.ComponentProps["loaderData"];

// Send just this family's invoice, and their sent ones with the pay link
function FamilyInvoices({ family, preview, invoices, formKey }: { family: LoaderData["family"]; preview: LoaderData["preview"]; invoices: LoaderData["invoices"]; formKey: string }) {
  const w = useTeamWords();
  if (!family) return null;
  return (
    <Card className="space-y-4 p-5">
      <div>
        <h2 className="font-semibold">Invoices</h2>
        {family.size > 1 && <p className="text-sm text-muted">For the whole {w.family}: {family.name}.</p>}
      </div>
      {preview ? (
        <div className="space-y-3 rounded-xl bg-primary-soft p-3 text-sm">
          <p className="font-semibold">Not invoiced yet: {formatCents(preview.totalCents)}</p>
          <ul className="space-y-1">
            {preview.lines.map((l, i) => (
              <li key={i} className="flex justify-between gap-3 text-muted">
                <span className="min-w-0">
                  {l.label}
                  {family.size > 1 && <span className="text-subtle"> · {l.who.split(" ")[0]}</span>}
                  <RefundableLine cents={l.refundableCents} />
                </span>
                <Amount cents={l.cents} />
              </li>
            ))}
          </ul>
          <RefundableFootnote lines={preview.lines} />
          <LedgerForm intent="sendFamily" formKey={formKey} submitLabel="Send their invoice">
            <p className={hintClass}>
              Emails it to {w.kind === "adult" ? "them" : "their parents"} with a link to pay on Venmo, and notifies them in the app. Only this {w.family}.
            </p>
          </LedgerForm>
        </div>
      ) : (
        <p className="text-sm text-muted">Nothing new to invoice.</p>
      )}
      {invoices.length > 0 && (
        <ul className="divide-y divide-line rounded-xl ring-1 ring-line">
          {invoices.map((inv) => (
            <li key={inv.id} className="space-y-1.5 px-3 py-2.5 text-sm">
              <div className="flex items-baseline justify-between gap-3">
                <span className="font-medium">Invoice #{inv.number}</span>
                <span className="tabular font-semibold">{formatCents(inv.totalCents)}</span>
              </div>
              <p className="text-xs text-muted">
                {inv.issuedAt.slice(0, 10)} · {inv.totalCents <= 0 ? "money back" : inv.remaining === 0 ? "paid" : inv.paid > 0 ? `${formatCents(inv.remaining)} left` : "due"}
              </p>
              <div className="flex flex-wrap gap-x-4 gap-y-1">
                {inv.payPath && <CopyLink path={inv.payPath} />}
                <LedgerForm intent="resendInvoice" formKey={`${formKey}-${inv.id}`} submitLabel="Email it again" variant="secondary" className="space-y-0">
                  <input type="hidden" name="invoiceId" value={inv.id} />
                </LedgerForm>
              </div>
            </li>
          ))}
        </ul>
      )}
    </Card>
  );
}

function CopyLink({ path }: { path: string }) {
  const [copied, setCopied] = useState(false);
  return (
    <button
      type="button"
      onClick={() => {
        navigator.clipboard?.writeText(`${window.location.origin}${path}`).then(() => {
          setCopied(true);
          setTimeout(() => setCopied(false), 1500);
        });
      }}
      className="tap text-sm font-semibold text-primary hover:underline"
    >
      {copied ? "Copied" : "Copy pay link"}
    </button>
  );
}

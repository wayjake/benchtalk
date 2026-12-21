import { useTeamWords } from "~/hooks/useTeamWords";
import type { Route } from "./+types/team.money.items-new";
import { useState } from "react";
import { data, redirect, useFetcher } from "react-router";
import { getUser } from "~/utils/auth.server";
import { requireTeamAccess } from "~/utils/team-access.server";
import { createExpense, newExpenseOptions } from "~/utils/finances-expense.server";
import { formatGameDate } from "~/utils/dates";
import { FormError, newFormKey } from "~/utils/ledger-forms.server";
import { CATEGORY_LABELS, FULL_SHARE, ITEM_CATEGORIES, LedgerError } from "~/utils/ledger";
import { parseCents } from "~/utils/money";
import { RefundableField, ShareEditor } from "~/components/money";
import { Alert, Button, Card, Page, PageHeader, cx, inputClass, labelClass } from "~/components/ui";
import { teamIdFromCode } from "~/utils/team-access.server";
import { teamPath } from "~/utils/team-path";

export function meta() {
  return [{ title: "New expense - BenchTalk" }];
}

export async function loader({ request, params }: Route.LoaderArgs) {
  const user = await getUser(request);
  const { team } = await requireTeamAccess((await teamIdFromCode(params.teamCode)), user.id);
  return data({ teamId: team.id, teamCode: team.code, formKey: newFormKey(), ...(await newExpenseOptions(team.id)) });
}

export async function action({ request, params }: Route.ActionArgs) {
  const user = await getUser(request);
  const { team } = await requireTeamAccess((await teamIdFromCode(params.teamCode)), user.id);
  try {
    const itemId = await createExpense(team.id, user, await request.formData());
    return redirect(teamPath(team, `finances/items/${itemId}`));
  } catch (e) {
    if (e instanceof LedgerError || e instanceof FormError) return data({ error: e.message }, { status: 400 });
    throw e;
  }
}

export default function NewExpense({ loaderData }: Route.ComponentProps) {
  const w = useTeamWords();
  const { teamCode, formKey, members, upcomingGames } = loaderData;
  const fetcher = useFetcher<{ error?: string }>();
  const busy = fetcher.state !== "idle";
  const [mode, setMode] = useState<"split" | "fixed">("split");
  const [total, setTotal] = useState("");
  const [rounding, setRounding] = useState<"cent" | "dollar">("dollar");

  return (
    <Page width="narrow">
      <PageHeader back={{ to: teamPath(teamCode, "finances"), label: "Finances" }} title="New expense" description={`What it's for, what it costs and who shares it. ${w.Families} see their share once you send invoices.`} />

      <fetcher.Form method="post" className="space-y-6">
        <input type="hidden" name="clientKey" value={`${formKey}:expense`} />
        {fetcher.data?.error && <Alert>{fetcher.data.error}</Alert>}

        <Card className="space-y-4 p-5">
          <div>
            <label htmlFor="name" className={labelClass}>What it's for</label>
            <input id="name" name="name" required maxLength={120} className={inputClass} placeholder="Surf Cup hotel" />
          </div>
          <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
            <div>
              <label htmlFor="category" className={labelClass}>Kind</label>
              <select id="category" name="category" defaultValue="tournament" className={inputClass}>
                {ITEM_CATEGORIES.map((c) => (
                  <option key={c} value={c}>{CATEGORY_LABELS[c]}</option>
                ))}
              </select>
            </div>
            <div>
              <label htmlFor="dueDate" className={labelClass}>
                Due <span className="font-normal text-muted">(optional)</span>
              </label>
              <input id="dueDate" name="dueDate" type="date" className={inputClass} />
            </div>
          </div>
          <div>
            <label htmlFor="details" className={labelClass}>
              Details for {w.families} <span className="font-normal text-muted">(optional)</span>
            </label>
            <textarea id="details" name="details" rows={2} maxLength={1000} className={cx(inputClass, "h-auto min-h-16 py-2.5")} placeholder="Entry fee plus the $400 referee deposit" />
          </div>
          <RefundableField />
        </Card>

        <Card className="space-y-4 p-5">
          <fieldset className="space-y-2">
            <legend className="mb-2 font-semibold">How it's shared</legend>
            {(
              [
                { value: "split", label: "Split a total", hint: "A full or half share each. People added later pay the same share." },
                { value: "fixed", label: "Each person's own amount", hint: "Like a merch order, where everyone owes something different." },
              ] as const
            ).map((o) => (
              <label key={o.value} className="flex cursor-pointer items-start gap-3 rounded-xl p-3 ring-1 ring-line transition hover:bg-surface-2 has-[:checked]:bg-primary-soft has-[:checked]:ring-primary">
                <input type="radio" name="mode" value={o.value} checked={mode === o.value} onChange={() => setMode(o.value)} className="mt-0.5" />
                <span>
                  <span className="block text-sm font-semibold">{o.label}</span>
                  <span className="block text-sm text-muted">{o.hint}</span>
                </span>
              </label>
            ))}
          </fieldset>
          {mode === "split" && (
            <>
              <div>
                <label htmlFor="total" className={labelClass}>Total</label>
                <div className="relative">
                  <span className="pointer-events-none absolute inset-y-0 left-3 flex items-center text-sm text-muted" aria-hidden>$</span>
                  <input
                    id="total"
                    name="total"
                    inputMode="decimal"
                    autoComplete="off"
                    required
                    value={total}
                    onChange={(e) => setTotal(e.target.value)}
                    placeholder="0.00"
                    className={cx(inputClass, "pl-7 tabular")}
                  />
                </div>
              </div>
              <label className="flex cursor-pointer items-start gap-3">
                <input type="checkbox" name="rounding" value="dollar" checked={rounding === "dollar"} onChange={(e) => setRounding(e.target.checked ? "dollar" : "cent")} className="mt-0.5" />
                <span className="text-sm">
                  <span className="block font-semibold">Round shares up to the dollar</span>
                  <span className="block text-muted">$116 instead of $115.79. The few extra dollars come back when you settle up.</span>
                </span>
              </label>
            </>
          )}
        </Card>

        {upcomingGames.length > 0 && (
          <Card className="p-5">
            <details>
              <summary className="cursor-pointer font-semibold">
                Games it's for <span className="font-normal text-muted">(optional)</span>
              </summary>
              <p className="mt-1 text-sm text-muted">Shows the cost on your schedule and each {w.family}'s share on theirs.</p>
              <ul className="mt-3 max-h-60 divide-y divide-line overflow-y-auto rounded-xl ring-1 ring-line">
                {upcomingGames.map((g) => (
                  <li key={g.id}>
                    <label className="flex min-h-11 cursor-pointer items-center gap-3 px-3 py-2 text-sm hover:bg-surface-2">
                      <input type="checkbox" name="gameId" value={g.id} />
                      <span className="w-28 shrink-0 text-muted">{formatGameDate(g.gameDate, { weekday: "short", month: "short", day: "numeric" })}</span>
                      <span className="min-w-0 truncate">vs {g.opponent}</span>
                    </label>
                  </li>
                ))}
              </ul>
            </details>
          </Card>
        )}

        <Card className="space-y-3 p-5">
          <p className="font-semibold">Who shares it</p>
          <ShareEditor
            key={mode}
            mode={mode}
            totalCents={mode === "split" ? parseCents(total) : null}
            rounding={rounding}
            // Every regular player to start; guests only if picked
            options={members.map((m) => ({ ...m, checked: m.key.startsWith("player:") && !m.guest, weight: FULL_SHARE, fixedCents: null }))}
          />
        </Card>

        <div className="flex justify-end">
          <Button type="submit" disabled={busy}>{busy ? "Saving…" : "Add expense"}</Button>
        </div>
      </fetcher.Form>
    </Page>
  );
}

import type { CSSProperties, ReactNode } from "react";
import { cx } from "~/components/ui";
import { FeaturePanel, PanelText } from "../FeatureTabs";
import { MockCard, MockPhone, MockTeamHeader, MockWindow } from "../mock";
import { Icon, ICON, PhoneIcon } from "../primitives";

// "The money" tab: the coach's Finances page with money in and out, and a family's Finances
// screen on the phone. The panel remounts each time its tab opens, so the mk-rise / mk-pop
// entrances below replay then.

const delay = (ms: number) => ({ "--d": `${ms}ms` }) as CSSProperties;

export function FinancesPanel() {
  return (
    <FeaturePanel
      eyebrow="The money"
      title="Every dollar in. Every dollar out."
      stage={
        <>
          <div className="mk-z1 absolute" style={{ left: 0, top: 20 }}>
            <CoachFinances />
          </div>
          <MockPhone className="absolute right-0 top-[70px]" style={{ transform: "rotate(4deg) scale(.74)", transformOrigin: "top right" }}>
            <FamilyFinances />
          </MockPhone>
        </>
      }
    >
      <PanelText>
        See what each family has paid you by Venmo, Zelle or cash. Track what went out for refs, entry fees and gear, so the season ends square.
      </PanelText>
      <ul className="m-0 mt-[22px] flex list-none flex-col gap-2.5 p-0 text-sm font-semibold">
        <li className="flex items-center gap-2.5">
          <span className="flex size-8 items-center justify-center rounded-lg bg-primary-soft text-primary">
            <Icon d={ICON.laptop} />
          </span>
          You, doing the books
        </li>
        <li className="flex items-center gap-2.5">
          <span className="flex size-8 items-center justify-center rounded-lg bg-coral-soft text-coral-ink">
            <PhoneIcon size={18} />
          </span>
          Families, paying in a tap
        </li>
      </ul>
    </FeaturePanel>
  );
}

// ---------------------------------------------------------------------------
// Desktop: the coach's Finances tab

const MONEY_IN = [
  { amount: "+$85.00", who: "Maya’s family", detail: "Venmo · invoice 12 · Mar 6" },
  { amount: "+$85.00", who: "Leo’s family", detail: "Zelle · Mar 6" },
  { amount: "+$170.00", who: "Sofia’s family", detail: "Cash · Mar 5" },
  { amount: "+$85.00", who: "Isla’s family", detail: "Venmo · Mar 4" },
];

const MONEY_OUT = [
  { amount: "−$1,100.00", who: "Tournament entry", detail: "Fronted by Coach Dana · paid back" },
  { amount: "−$640.00", who: "Referees, spring", detail: "From team cash · 8 games" },
  { amount: "−$240.00", who: "Team tent and goals", detail: "From team cash · receipt attached" },
];

function CoachFinances() {
  return (
    <MockWindow url="benchtalk.app/dashboard/team/k7m2q9r/finances" width={860} height={540} tilt={false}>
      <MockTeamHeader active="Finances" />
      <div className="min-h-0 flex-1 overflow-hidden bg-canvas px-5 py-[18px]">
        <div className="flex items-center gap-2.5">
          <span className="font-display text-[28px] leading-none font-bold">Finances</span>
          <span className="ml-auto flex gap-2">
            <WinButton>Invoices</WinButton>
            <WinButton>Record a payment</WinButton>
            <WinButton primary>New expense</WinButton>
          </span>
        </div>
        <div className="mt-3.5 flex gap-2.5">
          <Stat label="Collected" value="$2,340" className="text-success" />
          <Stat label="Paid out" value="$1,980" />
          <Stat label="Team cash" value="$360" />
          <Stat label="Families owe" value="$255" className="text-warning" />
        </div>
        <div className="mt-3 grid grid-cols-2 items-start gap-3">
          <MockCard className="overflow-hidden rounded-[12px]!">
            <div className="px-3.5 py-[11px] text-[13px] font-semibold">Money in</div>
            {MONEY_IN.map((row, i) => (
              <LedgerRow key={i} dir="in" {...row} wait={250 + i * 120} />
            ))}
          </MockCard>
          <MockCard className="overflow-hidden rounded-[12px]!">
            <div className="px-3.5 py-[11px] text-[13px] font-semibold">Money out</div>
            {MONEY_OUT.map((row, i) => (
              <LedgerRow key={i} dir="out" {...row} wait={400 + i * 120} />
            ))}
          </MockCard>
        </div>
      </div>
    </MockWindow>
  );
}

function WinButton({ primary = false, children }: { primary?: boolean; children: ReactNode }) {
  return (
    <span
      className={cx(
        "inline-flex h-[34px] items-center gap-1.5 rounded-lg px-3.5 text-[13px] font-semibold whitespace-nowrap",
        primary ? "bg-primary text-on-primary" : "bg-surface text-primary shadow-[inset_0_0_0_1px_var(--color-line-strong)]"
      )}
    >
      {children}
    </span>
  );
}

function Stat({ label, value, className = "text-ink" }: { label: string; value: string; className?: string }) {
  return (
    <MockCard className="flex-1 rounded-[12px]! px-3 py-2.5">
      <div className="text-xs text-muted">{label}</div>
      <div className={cx("font-display text-[26px] leading-[1.1] font-bold", className)}>{value}</div>
    </MockCard>
  );
}

// One line of money in (green, arrow down into the team) or out (grey, arrow up and away).
// Rows rise in one by one as the panel opens.
function LedgerRow({ dir, amount, who, detail, wait }: { dir: "in" | "out"; amount: string; who: string; detail: string; wait: number }) {
  const into = dir === "in";
  return (
    <div className="mk-rise flex items-center gap-2.5 border-t border-line px-3.5 py-[9px]" style={delay(wait)}>
      <span
        className={cx(
          "flex size-7 shrink-0 items-center justify-center rounded-full",
          into ? "bg-success-soft text-success" : "bg-surface-2 text-ink"
        )}
      >
        <Icon d={into ? "M12 5v14M6 13l6 6 6-6" : "M12 19V5M6 11l6-6 6 6"} size={15} stroke={2.6} />
      </span>
      <div className="min-w-0 flex-1">
        <div className="text-[13px]">
          <b className={into ? "text-success" : "text-ink"}>{amount}</b> · {who}
        </div>
        <div className="text-[11px] text-muted">{detail}</div>
      </div>
    </div>
  );
}

// ---------------------------------------------------------------------------
// Phone: a family's Finances tab

const SHARES = [
  { name: "Spring tournament", who: "Ava and Leo · 2 shares", amount: "$60.00" },
  { name: "Referee fees", who: "Ava and Leo · 2 shares", amount: "$20.00" },
  { name: "Team banner", who: "Your family", amount: "$5.00" },
];

function FamilyFinances() {
  return (
    <div className="flex flex-col gap-3 px-4 pt-1.5">
      <div>
        <div className="font-display text-[30px] leading-none font-bold">Finances</div>
        <div className="mt-1 text-[13px] text-muted">What you owe the team and what you've paid.</div>
      </div>
      <MockCard className="flex flex-col gap-3 p-4">
        <div>
          <div className="text-[13px] text-muted">You owe</div>
          <div className="mt-0.5 font-display text-[44px] leading-none font-bold">$85.00</div>
          <div className="mt-1 text-xs text-subtle">Invoice 12 · Sent Mar 2</div>
        </div>
        <div className="relative flex h-11 items-center justify-center rounded-[10px] bg-primary text-sm font-semibold text-on-primary">
          Pay $85.00 on Venmo
          {/* A tap on Pay, now and then */}
          <span className="mk-tap absolute top-1/2 left-1/2 -mt-[22px] -ml-[22px] size-11 rounded-full bg-on-primary/30" />
        </div>
        <div className="flex h-10 items-center justify-center rounded-[10px] border border-line-strong text-sm font-semibold text-ink">I sent a payment</div>
      </MockCard>
      <MockCard className="overflow-hidden">
        <div className="px-3.5 py-2.5 text-[13px] font-semibold text-muted">Your shares</div>
        {SHARES.map((share) => (
          <div key={share.name} className="flex items-center gap-2.5 border-t border-line px-3.5 py-[11px]">
            <div className="min-w-0 flex-1">
              <div className="text-sm font-semibold">{share.name}</div>
              <div className="text-xs text-subtle">{share.who}</div>
            </div>
            <span className="text-sm font-semibold">{share.amount}</span>
          </div>
        ))}
      </MockCard>
      <MockCard className="flex items-center gap-2.5 px-3.5 py-3">
        <span className="mk-pop flex size-[30px] items-center justify-center rounded-lg bg-success-soft text-success" style={delay(700)}>
          <Icon d={ICON.check} size={14} stroke={3} />
        </span>
        <div className="flex-1">
          <div className="text-sm font-semibold">Uniforms paid</div>
          <div className="text-xs text-subtle">$90.00 on Feb 12 · Receipt emailed</div>
        </div>
      </MockCard>
    </div>
  );
}

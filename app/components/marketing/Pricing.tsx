import { useRef, useState } from "react";
import { cx } from "~/components/ui";
import { ArrowIcon, Band, Container, Eyebrow, Icon, ICON, Lede } from "./primitives";
import { MockCard, MockChip } from "./mock";
import { Reveal, useInView } from "./Reveal";

// Free and Pro, as on the canvas's Pricing page. The rule behind the split: anything a family
// touches stays free; Pro is the coach's power tools and anything that costs storage or AI.
const FREE = [
  "Schedule, RSVPs, jobs and tournaments",
  "Team chat, channels, threads and email for families",
  "Announcements with Got it tracking",
  "Lineups and game day mode",
  "Expenses, invoices and Venmo or Zelle buttons",
  "Unlimited families and staff",
  "The iPhone app and notifications",
];

const PRO = [
  "The team photo and video feed",
  "Automatic Venmo and Zelle matching",
  "Settle up, receipts and your own invoice emails",
  "Tournament files and expense receipts",
  "Jobs by family report",
  "Unlimited roster imports and a monthly AI allowance",
  "Send from your own email address",
];

const PERIODS = {
  season: { label: "Per season", price: "$39", per: "per team, per 3\u2011month season", note: "A season is three months of Pro. Renew when the next one starts." },
  year: { label: "Per year", price: "$79", per: "per team, per year", note: "Twelve months of Pro for about half the price of four seasons." },
} as const;
type Period = keyof typeof PERIODS;

export function Pricing({ startHref, signedIn }: { startHref: string; signedIn: boolean }) {
  const [period, setPeriod] = useState<Period>("season");
  const ref = useRef<HTMLDivElement>(null);
  const inView = useInView(ref);
  const pro = PERIODS[period];
  // Pro is bought from a team's settings, so a signed-in coach goes to their team and anyone else signs up first
  const proHref = signedIn ? "/dashboard" : startHref;

  return (
    <Band tone="canvas" id="pricing">
      <Container>
        <div ref={ref} className="flex flex-wrap items-end justify-between gap-x-10 gap-y-6">
          <div className="min-w-0 flex-[0_1_760px]">
            <Reveal kind="fade">
              <Eyebrow>Pricing</Eyebrow>
            </Reveal>
            <Reveal as="h2" delay={100} className="mt-3.5 mb-0 font-display text-[clamp(52px,6.4cqw,92px)] leading-[.9] font-bold tracking-[-2px] text-balance">
              <span className="relative inline-block">
                Free
                <svg className="absolute -bottom-[0.2em] -left-[4%] h-[.32em] w-[108%]" viewBox="0 0 200 24" preserveAspectRatio="none" aria-hidden>
                  <path
                    d="M4 16 C 50 4, 120 2, 196 12"
                    pathLength={1}
                    fill="none"
                    className={cx("stroke-coral", inView ? "mk-draw" : "opacity-0 motion-reduce:opacity-100")}
                    style={{ ["--d" as string]: "500ms" }}
                    strokeWidth="7"
                    strokeLinecap="round"
                  />
                </svg>
              </span>{" "}
              for every team. Pro when you want more.
            </Reveal>
            <Reveal delay={200}>
              <Lede className="mt-[22px] max-w-[600px]">Run your whole season free. Pro adds the coach’s power tools, one price per team.</Lede>
            </Reveal>
          </div>
          <Reveal delay={250}>
            <div role="group" aria-label="Billing period" className="inline-flex rounded-xl bg-surface p-1 ring-1 ring-line ring-inset">
              {(Object.keys(PERIODS) as Period[]).map((key) => (
                <button
                  key={key}
                  type="button"
                  aria-pressed={period === key}
                  onClick={() => setPeriod(key)}
                  className={cx(
                    "inline-flex h-10 cursor-pointer items-center gap-2 rounded-[9px] px-[18px] text-[15px] font-semibold transition-colors duration-200",
                    period === key ? "bg-primary text-on-primary" : "text-ink hover:bg-surface-2"
                  )}
                >
                  {PERIODS[key].label}
                  {key === "year" ? <span className="rounded-full bg-success-soft px-[7px] py-0.5 text-xs font-bold text-success">Save half</span> : null}
                </button>
              ))}
            </div>
          </Reveal>
        </div>

        <div className="mt-12 flex flex-wrap gap-5">
          {/* Free */}
          <Reveal kind="up" delay={150} className="flex min-w-0 flex-[1_1_340px]">
            <MockCard className="flex w-full flex-col rounded-3xl p-8">
              <div className="flex items-center gap-2.5">
                <h3 className="m-0 text-[22px] font-semibold">Free</h3>
                <MockChip tone="success">Every team</MockChip>
              </div>
              <Price amount="$0" per="forever" />
              <p className="mt-3.5 mb-0 text-[17px] leading-normal text-muted">Everything it takes to run a team. Everything families touch is free, for good.</p>
              <Checklist items={FREE} tone="text-success" />
              <a
                href={startHref}
                className="mt-auto flex h-[52px] items-center justify-center rounded-[10px] bg-surface text-[17px] font-semibold text-primary no-underline ring-1 ring-line-strong ring-inset transition duration-200 hover:-translate-y-0.5 hover:text-primary-hover active:scale-[0.98]"
              >
                {signedIn ? "Go to your team" : "Start free"}
              </a>
            </MockCard>
          </Reveal>

          {/* Pro */}
          <Reveal kind="up" delay={250} className="flex min-w-0 flex-[1_1_340px]">
            <div className="relative flex w-full flex-col overflow-hidden rounded-3xl bg-primary p-8 text-on-primary shadow-[0_40px_70px_-30px_rgb(34_81_196/0.6)]">
              <svg
                aria-hidden
                className={cx("absolute -top-10 -right-[30px] h-[110px] w-[200px]", inView ? "mk-wipe" : "opacity-0 motion-reduce:opacity-100")}
                style={{ ["--d" as string]: "700ms" }}
                viewBox="0 0 200 110"
              >
                <path className="stroke-coral" d="M 14 98 C 70 40, 130 22, 214 14" fill="none" strokeWidth="24" strokeLinecap="round" />
              </svg>
              <div className="relative flex items-center gap-2.5">
                <h3 className="m-0 text-[22px] font-semibold">Pro</h3>
                <MockChip className="!bg-on-primary/20 !text-on-primary">Per team</MockChip>
              </div>
              {/* Keyed so the new price and note rise in when the period changes */}
              <div key={period} className="mk-panel-in relative">
                <Price amount={pro.price} per={pro.per} inverse />
                <p className="mt-3.5 mb-0 text-[17px] leading-normal">{pro.note}</p>
              </div>
              <Checklist items={PRO} tone="text-on-primary" className="relative" />
              <a
                href={proHref}
                className="group relative mt-auto flex h-[52px] items-center justify-center gap-2 rounded-[10px] bg-surface text-[17px] font-semibold text-primary-ink no-underline transition duration-200 hover:-translate-y-0.5 hover:text-primary-ink focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-on-primary active:scale-[0.98]"
              >
                Get Pro for your team
                <span className="transition-transform duration-200 group-hover:translate-x-1">
                  <ArrowIcon size={16} />
                </span>
              </a>
              <p className="relative mt-3 mb-0 text-center text-sm">Any coach on the team can buy it. Families never pay.</p>
            </div>
          </Reveal>

          {/* Leagues and clubs */}
          <Reveal kind="fade" delay={350} className="min-w-0 flex-[1_1_100%]">
            <div className="flex flex-wrap items-center gap-x-6 gap-y-3 rounded-[20px] bg-surface px-7 py-[22px] ring-[1.5px] ring-line-strong ring-inset">
              <div className="min-w-0 flex-[1_1_360px]">
                <div className="flex items-center gap-2.5">
                  <h3 className="m-0 text-xl font-semibold">Leagues and clubs</h3>
                  <MockChip>Coming later</MockChip>
                </div>
                <p className="mt-1.5 mb-0 text-base leading-normal text-muted">Pro for every team in your club, with one bill. We’re working with a few clubs now.</p>
              </div>
              <a href="/clubs" className="group inline-flex items-center gap-1.5 text-base font-semibold">
                Tell us about your club
                <span className="transition-transform duration-200 group-hover:translate-x-1">
                  <ArrowIcon size={16} />
                </span>
              </a>
            </div>
          </Reveal>
        </div>
      </Container>
    </Band>
  );
}

function Price({ amount, per, inverse = false }: { amount: string; per: string; inverse?: boolean }) {
  return (
    <div className="mt-[18px] flex items-baseline gap-2.5">
      <span className="font-display text-[88px] leading-[.85] font-bold tracking-[-2px]">{amount}</span>
      <span className={cx("text-base", inverse ? "text-on-primary" : "text-muted")}>{per}</span>
    </div>
  );
}

function Checklist({ items, tone, className }: { items: readonly string[]; tone: string; className?: string }) {
  return (
    <ul className={cx("mt-6 mb-0 flex list-none flex-col gap-3 p-0 pb-7", className)}>
      {items.map((item) => (
        <li key={item} className="flex items-start gap-2.5 text-base leading-[1.4]">
          <span className={cx("mt-px shrink-0", tone)}>
            <Icon d={ICON.check} size={18} stroke={2.6} />
          </span>
          {item}
        </li>
      ))}
    </ul>
  );
}

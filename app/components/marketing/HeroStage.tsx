import type { CSSProperties } from "react";
import { cx } from "~/components/ui";
import { ICON } from "./primitives";
import {
  MockAvatar,
  MockCard,
  MockChip,
  MockDateTile,
  MockPhone,
  MockRsvpBar,
  MockTeamHeader,
  MockToast,
  MockWindow,
  type MockTone,
} from "./mock";

// The hero's picture: the coach's week on a laptop, an announcement tracker on a phone in
// front of it, and two notifications floating over them. It swings in after the words.
export function HeroStage() {
  return (
    <div className="mk-herostage relative h-[640px] min-w-0 flex-[1_1_560px]">
      <div className="mk-z1 absolute top-5 left-[170px]">
        <MockWindow url="benchtalk.app/dashboard/team/k7m2q9r" className="mk-swing" style={d(450)}>
          <MockTeamHeader active="Overview" counts={{ Finances: 2, Messages: 2 }} />
          <ThisWeek />
        </MockWindow>
      </div>
      <MockPhone
        className="mk-lift absolute top-[200px] left-[-20px]"
        style={{ transform: "rotate(-5deg) scale(.7)", transformOrigin: "top left", ...d(750) }}
      >
        <AnnouncementTracker />
      </MockPhone>
      <MockToast className="top-[540px] left-[290px]" icon={ICON.check} tone="success" title="Ava’s family is going" detail="Saturday vs Lightning · just now" delay={1300} />
      <MockToast
        className="top-[-14px] left-[470px]"
        icon={ICON.bell}
        tone="primary"
        title="Practice moved to Field 4"
        detail="Every family was told"
        delay={1600}
        bobDelay={-2.5}
      />
    </div>
  );
}

// ---------------------------------------------------------------------------
// The laptop: Overview, "This week"

const EVENTS = [
  { day: "SAT", date: 7, kind: "game", title: "vs Lightning", when: "9:00 AM · Field 4, Central Park", going: 12, maybe: 2, bar: [75, 12, 6] },
  { day: "TUE", date: 10, kind: "practice", title: "Practice", when: "5:30 – 6:45 PM · Field 2", going: 14, maybe: 0, bar: [88, 0, 0] },
  { day: "THU", date: 12, kind: "practice", title: "Practice", when: "5:30 – 6:45 PM · Field 4", going: 9, maybe: 3, bar: [56, 19, 6] },
] as const;

const NEEDS_YOU = [
  { text: "1 family hasn’t answered for Saturday", action: "Remind" },
  { text: "2 payments to confirm", action: "Review" },
  { text: "Picture day: 2 haven’t seen it", action: "Open" },
];

function ThisWeek() {
  return (
    <div className="min-h-0 flex-1 overflow-hidden bg-canvas px-5 py-[18px]">
      <div className="flex items-baseline gap-2.5">
        <span className="font-display text-[28px] leading-none font-bold">This week</span>
        <span className="text-[13px] text-muted">Mar 7 – 13</span>
        <span className="ml-auto flex gap-2">
          <span className="inline-flex h-[34px] items-center rounded-lg bg-surface px-3.5 text-[13px] font-semibold whitespace-nowrap text-primary shadow-[inset_0_0_0_1px_var(--color-line-strong)]">
            Message families
          </span>
          <span className="inline-flex h-[34px] items-center rounded-lg bg-primary px-3.5 text-[13px] font-semibold whitespace-nowrap text-on-primary">Schedule game</span>
        </span>
      </div>
      <div className="mt-3.5 grid grid-cols-[3fr_2fr] gap-3.5">
        <div className="flex flex-col gap-2">
          {EVENTS.map((e, i) => (
            <MockCard key={e.date} className="mk-rise flex items-center gap-3 rounded-xl px-3 py-2.5" style={d(1100 + i * 120)}>
              <MockDateTile day={e.day} date={e.date} kind={e.kind} />
              <div className="flex min-w-0 flex-1 flex-col gap-0.5">
                <span className={cx("text-[10px] font-semibold tracking-[.4px]", e.kind === "game" ? "text-game" : "text-practice")}>
                  {e.kind === "game" ? "GAME" : "PRACTICE"}
                </span>
                <span className="text-sm font-semibold">{e.title}</span>
                <span className="text-xs text-muted">{e.when}</span>
              </div>
              <div className="flex w-[150px] flex-col items-end gap-[5px]">
                <span className="text-xs text-muted">
                  <b className="text-ink">{e.going} going</b> · {e.maybe} maybe
                </span>
                <MockRsvpBar going={e.bar[0]} maybe={e.bar[1]} no={e.bar[2]} />
              </div>
            </MockCard>
          ))}
        </div>
        <div className="flex flex-col gap-3">
          <MockCard className="mk-rise rounded-xl px-3.5 py-3" style={d(1300)}>
            <div className="mb-1 text-[13px] font-semibold">Needs you</div>
            {NEEDS_YOU.map((n) => (
              <div key={n.text} className="flex items-center gap-2.5 border-t border-line py-2.5">
                <span className="mk-pulse size-2 shrink-0 rounded-full bg-warning text-warning" />
                <span className="flex-1 text-[13px]">{n.text}</span>
                <span className="text-xs font-semibold text-primary">{n.action}</span>
              </div>
            ))}
          </MockCard>
          <MockCard className="mk-rise rounded-xl px-3.5 py-3" style={d(1450)}>
            <div className="mb-1 text-[13px] font-semibold">Messages</div>
            <MessageRow from="from-practice" to="to-primary" name="Maya’s family" text="Is Saturday still on with the rain?" />
            <MessageRow from="from-coral" to="to-game" name="Team chat" text="Coach Sam: Bring both jerseys" />
          </MockCard>
        </div>
      </div>
    </div>
  );
}

function MessageRow({ from, to, name, text }: { from: string; to: string; name: string; text: string }) {
  return (
    <div className="flex gap-2.5 border-t border-line py-[9px]">
      <MockAvatar from={from} to={to} />
      <div className="min-w-0 flex-1">
        <div className="text-[13px] font-semibold">{name}</div>
        <div className="truncate text-xs text-muted">{text}</div>
      </div>
    </div>
  );
}

// ---------------------------------------------------------------------------
// The phone: who has seen "Picture day is Saturday"

const RECIPIENTS: { family: string; via: string; status: string; tone: MockTone; check?: boolean }[] = [
  { family: "Ava & Leo's family", via: "App · 7:14 PM", status: "Got it", tone: "success", check: true },
  { family: "Maya's family", via: "Email · 7:20 PM", status: "Got it", tone: "success", check: true },
  { family: "Sofia's family", via: "App · 7:31 PM", status: "Got it", tone: "success", check: true },
  { family: "Isla's family", via: "Email · 8:02 PM", status: "Opened", tone: "neutral" },
  { family: "Zoe's family", via: "Email", status: "Not opened", tone: "warning" },
];

function AnnouncementTracker() {
  return (
    <div className="flex flex-col gap-3 px-4 pt-1.5">
      <div>
        <div className="text-xs text-muted">Announcement</div>
        <div className="mt-0.5 font-display text-[28px] leading-[1.05] font-bold">Picture day is Saturday</div>
        <div className="mt-1.5 text-xs text-muted">
          Sent by Coach Dana · Today 7:12 PM
          <br />
          To coaches and all 16 families
        </div>
      </div>
      <MockCard className="p-3.5">
        <div className="flex items-baseline justify-between">
          <span className="text-[15px] font-semibold">14 of 16 got it</span>
          <span className="text-[13px] text-muted">88%</span>
        </div>
        <div className="mt-2.5 h-2 overflow-hidden rounded bg-surface-2">
          {/* The bar fills as the phone arrives */}
          <div className="mk-wipe h-full w-[88%] rounded bg-success" style={d(1500)} />
        </div>
        <div className="mt-3 flex h-10 items-center justify-center rounded-[10px] border border-line-strong text-sm font-semibold text-primary">Remind 2 families</div>
      </MockCard>
      <div className="flex gap-1.5">
        <Pill on>All 16</Pill>
        <Pill>Got it 14</Pill>
        <Pill>Waiting 2</Pill>
      </div>
      <MockCard className="overflow-hidden">
        {RECIPIENTS.map((r, i) => (
          <div key={r.family} className={cx("flex items-center gap-2.5 px-3.5 py-2.5", i > 0 && "border-t border-line")}>
            <div className="min-w-0 flex-1">
              <div className="text-sm font-semibold">{r.family}</div>
              <div className="text-xs text-subtle">{r.via}</div>
            </div>
            <span className="mk-pop" style={d(1700 + i * 140)}>
              <MockChip tone={r.tone} check={r.check}>
                {r.status}
              </MockChip>
            </span>
          </div>
        ))}
      </MockCard>
    </div>
  );
}

function Pill({ on = false, children }: { on?: boolean; children: string }) {
  return (
    <span
      className={cx(
        "flex h-[30px] items-center rounded-[15px] px-3 text-xs font-semibold",
        on ? "bg-ink text-on-primary" : "border border-line-strong bg-surface"
      )}
    >
      {children}
    </span>
  );
}

function d(ms: number) {
  return { "--d": `${ms}ms` } as CSSProperties;
}

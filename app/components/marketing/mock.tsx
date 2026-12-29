import type { CSSProperties, ReactNode } from "react";
import { cx } from "~/components/ui";
import { BenchTalkTile } from "~/components/AppMark";
import { Icon, ICON } from "./primitives";

// Drawings of the app for the marketing pages: a browser window, an iPhone, cards, chips and
// toasts. They're pictures, so every one is aria-hidden; the words around them carry the meaning.
// Drawn at the design canvas's full size; the mk-z1 / mk-ph classes (marketing.css) scale them
// down on narrower pages.

// ---------------------------------------------------------------------------
// Browser window

export function MockWindow({
  url,
  width = 900,
  height = 560,
  tilt = true,
  className,
  style,
  children,
}: {
  url: string;
  width?: number;
  height?: number;
  /** The design's resting 3D tilt, leaning toward the phone on the right */
  tilt?: boolean;
  className?: string;
  style?: CSSProperties;
  children: ReactNode;
}) {
  return (
    <div
      aria-hidden
      className={cx(
        "flex flex-col overflow-hidden rounded-[14px] bg-surface font-sans text-ink shadow-[0_50px_90px_-40px_rgb(16_27_45/0.5),0_0_0_1px_rgb(16_27_45/0.08)]",
        className
      )}
      style={{
        width,
        height,
        transform: tilt ? "perspective(2200px) rotateY(-12deg) rotateX(4deg)" : undefined,
        transformOrigin: "right center",
        ...style,
      }}
    >
      <div className="flex h-[34px] shrink-0 items-center gap-[7px] bg-surface-2 px-3.5">
        <span className="size-2.5 rounded-full bg-line-strong" />
        <span className="size-2.5 rounded-full bg-line-strong" />
        <span className="size-2.5 rounded-full bg-line-strong" />
        <div className="mx-auto flex h-[22px] max-w-[380px] flex-1 items-center justify-center gap-1.5 rounded-md bg-surface text-[11px] text-muted">
          <Icon d={ICON.lock} size={11} />
          {url}
        </div>
        <span className="w-11" />
      </div>
      {children}
    </div>
  );
}

// The coach's team header inside a MockWindow: logo, team, bell, avatar and the tab row
const TEAM_TABS = ["Overview", "Schedule", "Roster", "Tasks", "Finances", "Messages", "Feed", "Settings"] as const;
export type MockTeamTab = (typeof TEAM_TABS)[number];

export function MockTeamHeader({ active, counts = {} }: { active: MockTeamTab; counts?: Partial<Record<MockTeamTab, number>> }) {
  return (
    <div className="shrink-0 border-b border-line bg-surface">
      <div className="flex h-[46px] items-center gap-2.5 px-5">
        <BenchTalkTile size={24} />
        <span className="font-display text-[19px] font-bold">Thunder</span>
        <span className="text-xs text-muted">U10 Girls</span>
        <span className="ml-auto flex items-center gap-3 text-muted">
          <Icon d={ICON.help} />
          <Icon d={ICON.bell} />
          <MockAvatar initials="DM" from="from-primary" to="to-game" size={28} />
        </span>
      </div>
      <div className="flex gap-[22px] px-5">
        {TEAM_TABS.map((tab) => (
          <span
            key={tab}
            className={cx(
              "inline-flex h-[38px] items-center text-[13px] font-semibold",
              tab === active ? "text-ink shadow-[inset_0_-2px_0_var(--color-primary)]" : "text-muted"
            )}
          >
            {tab}
            {counts[tab] ? <MockCount n={counts[tab]!} /> : null}
          </span>
        ))}
      </div>
    </div>
  );
}

export function MockCount({ n, className }: { n: number; className?: string }) {
  return (
    <span className={cx("ml-[5px] inline-flex h-4 min-w-4 items-center justify-center rounded-lg bg-primary px-1 text-[10px] text-on-primary", className)}>
      {n}
    </span>
  );
}

// ---------------------------------------------------------------------------
// iPhone

// Shrink a phone with `zoom`, never a transform `scale`: zoom lays it out and draws it at its
// real size, while a scaled (and turned) phone is drawn full size and resampled, which blurs
// its text. The outer box takes the className and style (position, rotate, animations); the
// zoom goes on the frame inside, so it doesn't move the phone. Narrow pages shrink it further
// with --ph-zoom (marketing.css).
export function MockPhone({
  zoom = 1,
  className,
  style,
  screenClassName = "bg-canvas text-ink",
  statusClassName,
  children,
}: {
  /** Drawn size, as a fraction of the 340 × 720 design */
  zoom?: number;
  className?: string;
  style?: CSSProperties;
  screenClassName?: string;
  /** Status bar text color, when the screen's top is dark */
  statusClassName?: string;
  children: ReactNode;
}) {
  return (
    <div aria-hidden className={cx("mk-ph w-fit shrink-0", className)} style={style}>
      <div
        className="box-border h-[720px] w-[340px] rounded-[54px] bg-ink p-2.5 shadow-[0_40px_70px_-24px_rgb(10_20_50/0.55)]"
        style={{ zoom: `calc(${zoom} * var(--ph-zoom, 1))` }}
      >
        <div className={cx("relative h-full w-full overflow-hidden rounded-[44px] font-sans", screenClassName)}>
          <div className="absolute top-2.5 left-1/2 z-20 -ml-[46px] h-[26px] w-[92px] rounded-[13px] bg-ink" />
          <MockStatusBar className={statusClassName} />
          {children}
        </div>
      </div>
    </div>
  );
}

export function MockStatusBar({ className }: { className?: string }) {
  return (
    <div className={cx("relative z-10 flex h-[46px] items-center justify-between px-[30px] text-sm font-semibold", className)}>
      <span>9:41</span>
      <svg width="44" height="12" viewBox="0 0 44 12" fill="currentColor" aria-hidden>
        <rect x="0" y="8" width="3" height="4" rx="1" />
        <rect x="5" y="5.5" width="3" height="6.5" rx="1" />
        <rect x="10" y="3" width="3" height="9" rx="1" />
        <rect x="15" y="0.5" width="3" height="11.5" rx="1" />
        <rect x="22" y="1" width="19" height="10" rx="3" fill="none" stroke="currentColor" strokeWidth="1.2" />
        <rect x="24" y="3" width="15" height="6" rx="1.5" />
      </svg>
    </div>
  );
}

// ---------------------------------------------------------------------------
// Pieces inside the screens

export function MockCard({ className, style, children }: { className?: string; style?: CSSProperties; children: ReactNode }) {
  return (
    <div className={cx("rounded-[18px] bg-surface shadow-[0_0_0_1px_rgb(223_228_234/0.7)]", className)} style={style}>
      {children}
    </div>
  );
}

const CHIP_TONES = {
  success: "bg-success-soft text-success",
  warning: "bg-warning-soft text-warning",
  danger: "bg-danger-soft text-danger",
  neutral: "bg-surface-2 text-muted",
  primary: "bg-primary-soft text-primary-ink",
  game: "bg-game text-on-game",
  practice: "bg-practice-soft text-practice-ink",
  coral: "bg-coral-soft text-coral-ink",
} as const;
export type MockTone = keyof typeof CHIP_TONES;

export function MockChip({ tone = "neutral", check = false, className, children }: { tone?: MockTone; check?: boolean; className?: string; children: ReactNode }) {
  return (
    <span className={cx("inline-flex h-5 items-center gap-[3px] rounded-md px-[7px] text-[11px] font-semibold whitespace-nowrap", CHIP_TONES[tone], className)}>
      {check ? <Icon d={ICON.check} size={12} stroke={3} /> : null}
      {children}
    </span>
  );
}

// Initials (or nothing) on a two-token gradient, like PersonAvatar
export function MockAvatar({
  initials,
  from = "from-primary",
  to = "to-game",
  size = 26,
  className,
}: {
  initials?: string;
  /** Tailwind gradient stops from tokens: from-primary, to-game, from-coral, ... */
  from?: string;
  to?: string;
  size?: number;
  className?: string;
}) {
  return (
    <span
      className={cx("flex shrink-0 items-center justify-center rounded-full bg-linear-135 text-[11px] font-semibold text-on-primary", from, to, className)}
      style={{ width: size, height: size }}
    >
      {initials}
    </span>
  );
}

// The design's date tile: plum for games, pale teal for practices
export function MockDateTile({ day, date, kind, className }: { day: string; date: string | number; kind: "game" | "practice"; className?: string }) {
  return (
    <div
      className={cx(
        "flex h-[47px] w-[42px] shrink-0 flex-col items-center justify-center rounded-lg",
        kind === "game" ? "bg-game text-on-game" : "bg-practice-soft text-practice-ink",
        className
      )}
    >
      <span className="text-[10px] font-semibold">{day}</span>
      <span className="font-display text-xl leading-none font-bold">{date}</span>
    </div>
  );
}

// A notification floating beside a mock-up. Pops in, then bobs.
export function MockToast({
  icon,
  tone = "success",
  title,
  detail,
  className,
  style,
  delay = 0,
  bobDelay = 0,
}: {
  icon: string;
  tone?: "success" | "primary" | "warning" | "coral";
  title: string;
  detail: string;
  className?: string;
  style?: CSSProperties;
  /** ms before it pops in */
  delay?: number;
  /** s offset of its bob, so two toasts don't move together */
  bobDelay?: number;
}) {
  const tile = { success: "bg-success-soft text-success", primary: "bg-primary-soft text-primary", warning: "bg-warning-soft text-warning", coral: "bg-coral-soft text-coral-ink" }[tone];
  return (
    <div aria-hidden className={cx("mk-toast mk-pop absolute", className)} style={{ "--d": `${delay}ms`, ...style } as CSSProperties}>
      <div
        className="mk-bob flex items-center gap-2.5 rounded-[14px] bg-surface py-2.5 pr-3.5 pl-2.5 shadow-[0_18px_40px_-12px_rgb(16_27_45/0.35),0_0_0_1px_rgb(16_27_45/0.06)]"
        style={{ "--bob-d": `${bobDelay}s` } as CSSProperties}
      >
        <span className={cx("flex size-[34px] shrink-0 items-center justify-center rounded-[10px]", tile)}>
          <Icon d={icon} size={18} stroke={2.4} />
        </span>
        <span className="flex flex-col gap-px whitespace-nowrap">
          <span className="text-sm font-semibold">{title}</span>
          <span className="text-xs text-muted">{detail}</span>
        </span>
      </div>
    </div>
  );
}

// An RSVP bar: going / maybe / can't, as percentages of the team
export function MockRsvpBar({ going, maybe, no, className }: { going: number; maybe: number; no: number; className?: string }) {
  return (
    <div className={cx("flex h-1.5 w-full overflow-hidden rounded-[3px] bg-surface-2", className)}>
      <span className="bg-success" style={{ width: `${going}%` }} />
      <span className="bg-warning" style={{ width: `${maybe}%` }} />
      <span className="bg-danger" style={{ width: `${no}%` }} />
    </div>
  );
}

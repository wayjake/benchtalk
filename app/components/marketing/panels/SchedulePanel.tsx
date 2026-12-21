import type { CSSProperties, ReactNode } from "react";
import { cx } from "~/components/ui";
import { FeaturePanel, PanelText } from "../FeatureTabs";
import { MockCard, MockChip, MockDateTile, MockPhone, MockRsvpBar, MockTeamHeader, MockWindow } from "../mock";
import { Icon, ICON, PhoneIcon } from "../primitives";

// "Scheduling" in the five-things rotor: the coach's season on the desktop, the family's on the phone.
export function SchedulePanel() {
  return (
    <FeaturePanel
      eyebrow="Scheduling"
      title="The whole season, even the parts not set yet."
      stage={
        <>
          <div className="mk-z1 absolute" style={{ left: 0, top: 20 }}>
            <MockWindow url="benchtalk.app/dashboard/team/k7m2q9r/games" width={860} height={540} tilt={false}>
              <MockTeamHeader active="Schedule" />
              <CoachSchedule />
            </MockWindow>
          </div>
          <MockPhone className="absolute top-[70px] right-0" style={{ transform: "rotate(4deg) scale(.74)", transformOrigin: "top right" }}>
            <FamilySchedule />
          </MockPhone>
        </>
      }
    >
      <PanelText>
        Add games and weekly practices in a few taps. Pencil in a tournament before the bracket is out, with the rules and field maps attached.
      </PanelText>
      <PanelWho coach="You, planning the season" family="Families, saving the dates" />
    </FeaturePanel>
  );
}

// Who each side of the stage is for: the coach at a laptop, families on their phones.
// Shared with JobsPanel.
export function PanelWho({ coach, family }: { coach: string; family: string }) {
  return (
    <ul className="m-0 mt-[22px] flex list-none flex-col gap-2.5 p-0 text-sm font-semibold">
      <li className="flex items-center gap-2.5">
        <span className="flex size-8 items-center justify-center rounded-lg bg-primary-soft text-primary">
          <Icon d={ICON.laptop} />
        </span>
        {coach}
      </li>
      <li className="flex items-center gap-2.5">
        <span className="flex size-8 items-center justify-center rounded-lg bg-coral-soft text-coral-ink">
          <PhoneIcon size={18} />
        </span>
        {family}
      </li>
    </ul>
  );
}

// A CSS entrance's delay. FeatureTabs remounts the open panel, so these replay on every tab.
const at = (ms: number) => ({ "--d": `${ms}ms` }) as CSSProperties;

// ---------------------------------------------------------------------------
// Desktop: the Schedule tab

function Button({ primary = false, children }: { primary?: boolean; children: ReactNode }) {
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

function RsvpSummary({ going, maybe, bar, delay }: { going: number; maybe: number; bar: [number, number, number]; delay: number }) {
  return (
    <div className="flex w-[150px] flex-col items-end gap-[5px]">
      <span className="text-xs text-muted">
        <b className="text-ink">{going} going</b> · {maybe} maybe
      </span>
      <div className="mk-wipe w-full" style={at(delay)}>
        <MockRsvpBar going={bar[0]} maybe={bar[1]} no={bar[2]} />
      </div>
    </div>
  );
}

function EventRow({
  day,
  date,
  kind,
  title,
  detail,
  rsvp,
}: {
  day: string;
  date: number;
  kind: "game" | "practice";
  title: ReactNode;
  detail: string;
  rsvp: ReactNode;
}) {
  return (
    <MockCard className="flex items-center gap-3 rounded-xl! px-3 py-2.5">
      <MockDateTile day={day} date={date} kind={kind} />
      <div className="flex min-w-0 flex-1 flex-col gap-0.5">
        <span className={cx("text-[10px] font-semibold tracking-[.4px]", kind === "game" ? "text-game" : "text-practice")}>
          {kind === "game" ? "GAME" : "PRACTICE"}
        </span>
        <span className="text-sm font-semibold">{title}</span>
        <span className="text-xs text-muted">{detail}</span>
      </div>
      {rsvp}
    </MockCard>
  );
}

const PAPERCLIP = "M21 11l-8.5 8.5a5 5 0 0 1-7-7L14 4a3.5 3.5 0 0 1 5 5l-8.5 8.5a2 2 0 0 1-3-3L15 7";

function FileChip({ delay, children }: { delay: number; children: ReactNode }) {
  return (
    <span
      className="mk-pop inline-flex h-5 items-center gap-1 rounded-md bg-surface px-[7px] text-[11px] font-semibold text-muted shadow-[inset_0_0_0_1px_var(--color-line)]"
      style={at(delay)}
    >
      <Icon d={PAPERCLIP} size={11} />
      {children}
    </span>
  );
}

// The tournament penciled in before its games are known: a pale plum card with its files.
// The design's pale plum fill and edge are the game token at 5% and 30%.
function TournamentRow() {
  return (
    <div className="flex items-center gap-3 rounded-xl bg-game/5 p-3 ring-[1.5px] ring-game/30 ring-inset">
      <div className="flex h-[50px] w-[46px] shrink-0 flex-col items-center justify-center rounded-lg bg-game text-on-game">
        <span className="text-[9px] font-semibold">FEB</span>
        <span className="font-display text-base leading-none font-bold">14–16</span>
      </div>
      <div className="flex min-w-0 flex-1 flex-col gap-1">
        <span className="flex items-center gap-1.5">
          <span className="text-[10px] font-semibold tracking-[.4px] text-game">TOURNAMENT</span>
          <MockChip tone="warning">Penciled in</MockChip>
        </span>
        <span className="text-sm font-semibold">Presidents’ Day Cup · games to come</span>
        <span className="flex gap-1.5">
          <FileChip delay={900}>Rules.pdf</FileChip>
          <FileChip delay={1020}>Field map.pdf</FileChip>
          <FileChip delay={1140}>Hotel block.pdf</FileChip>
        </span>
      </div>
    </div>
  );
}

function CoachSchedule() {
  const rows = [
    <EventRow
      key="sat7"
      day="SAT"
      date={7}
      kind="game"
      title="vs Lightning · Home"
      detail="9:00 AM · Arrive by 8:30 · Field 4, Central Park"
      rsvp={<RsvpSummary going={12} maybe={2} bar={[75, 12, 6]} delay={450} />}
    />,
    <EventRow
      key="tue10"
      day="TUE"
      date={10}
      kind="practice"
      title={
        <>
          Practice <MockChip tone="practice">Weekly · Tue and Thu</MockChip>
        </>
      }
      detail="5:30 – 6:45 PM · Arrive 15 min early · Field 2"
      rsvp={<RsvpSummary going={14} maybe={0} bar={[88, 0, 0]} delay={570} />}
    />,
    <TournamentRow key="cup" />,
    <EventRow
      key="sat21"
      day="SAT"
      date={21}
      kind="game"
      title="at Comets · Away"
      detail="10:30 AM · Riverside Park"
      rsvp={<RsvpSummary going={6} maybe={1} bar={[38, 6, 0]} delay={810} />}
    />,
  ];
  return (
    <div className="min-h-0 flex-1 overflow-hidden bg-canvas px-5 py-[18px]">
      <div className="flex items-center gap-2.5">
        <span className="font-display text-[28px] leading-none font-bold">Schedule</span>
        <span className="ml-auto flex gap-2">
          <Button>Add tournament</Button>
          <Button>Add practices</Button>
          <Button primary>
            <Icon d={ICON.plus} size={14} />
            Schedule game
          </Button>
        </span>
      </div>
      <div className="mt-2 text-xs font-semibold text-muted">FEBRUARY</div>
      <div className="mt-2 flex flex-col gap-2">
        {rows.map((row, i) => (
          <div key={row.key} className="mk-rise" style={at(150 + i * 120)}>
            {row}
          </div>
        ))}
      </div>
    </div>
  );
}

// ---------------------------------------------------------------------------
// Phone: the family's schedule, with the tournament saved to their calendar

function PhoneEvent({ day, date, kind, title, detail }: { day: string; date: number; kind: "game" | "practice"; title: string; detail: string }) {
  return (
    <MockCard className="flex items-center gap-3 px-3.5 py-3">
      <div
        className={cx(
          "flex h-[49px] w-11 shrink-0 flex-col items-center justify-center rounded-lg",
          kind === "game" ? "bg-game text-on-game" : "bg-practice-soft text-practice-ink"
        )}
      >
        <span className="text-[10px] font-semibold">{day}</span>
        <span className="font-display text-[21px] leading-none font-bold">{date}</span>
      </div>
      <div className="min-w-0">
        <div className="text-[15px] font-semibold">{title}</div>
        <div className="mt-0.5 text-xs text-muted">{detail}</div>
      </div>
    </MockCard>
  );
}

function OnPlumChip({ children }: { children: ReactNode }) {
  return <span className="inline-flex h-5 items-center rounded-md bg-on-primary/18 px-[7px] text-[11px] font-semibold text-on-primary">{children}</span>;
}

// The design's second gradient stop is a darker plum with no token, so it's mixed from game and ink
function TournamentCard() {
  return (
    <div className="flex flex-col gap-2 rounded-[18px] bg-[linear-gradient(140deg,var(--color-game),color-mix(in_oklab,var(--color-game),var(--color-ink)_25%))] p-4 text-on-primary">
      <span className="text-[11px] font-semibold tracking-[.4px] opacity-85">TOURNAMENT · 3 DAYS</span>
      <span className="font-display text-[28px] leading-none font-bold">Presidents’ Day Cup</span>
      <span className="text-[13px]">
        Sat, Feb 14 – Mon, Feb 16
        <br />
        Great Park, Irvine
      </span>
      <div className="mt-0.5 flex gap-1.5">
        <OnPlumChip>Games to come</OnPlumChip>
        <OnPlumChip>Stay Saturday night</OnPlumChip>
      </div>
      <span className="mk-pop mt-1.5 flex h-10 items-center justify-center rounded-[10px] bg-surface text-sm font-semibold text-primary-ink" style={at(1250)}>
        In your calendar
      </span>
    </div>
  );
}

function FamilySchedule() {
  return (
    <div className="flex flex-col gap-3 px-4 pt-1.5">
      <div>
        <div className="font-display text-[30px] leading-none font-bold">Schedule</div>
        <div className="mt-1 text-[13px] text-muted">Thunder · U10 Girls</div>
      </div>
      <div className="mk-rise" style={at(350)}>
        <PhoneEvent day="SAT" date={7} kind="game" title="vs Lightning" detail="9:00 AM · Arrive by 8:30 · Field 4" />
      </div>
      <div className="mk-rise" style={at(500)}>
        <PhoneEvent day="TUE" date={10} kind="practice" title="Practice" detail="5:30 – 6:45 PM · Field 2" />
      </div>
      <div className="mt-1 text-xs font-semibold text-muted">FEBRUARY</div>
      <div className="mk-pop" style={at(700)}>
        <TournamentCard />
      </div>
      <div className="mk-rise" style={at(850)}>
        <PhoneEvent day="THU" date={12} kind="practice" title="Practice" detail="5:30 – 6:45 PM · Field 2" />
      </div>
    </div>
  );
}

import type { CSSProperties, ReactNode } from "react";
import { cx } from "~/components/ui";
import { FeaturePanel, PanelText } from "../FeatureTabs";
import { MockCard, MockChip, MockPhone, MockRsvpBar, MockTeamHeader, MockToast, MockWindow } from "../mock";
import { Icon, ICON } from "../primitives";
import { PanelWho } from "./SchedulePanel";

// "Game day" in the five-things rotor: the coach's event page with its jobs, and a family's game card.
export function JobsPanel() {
  return (
    <FeaturePanel
      eyebrow="Game day"
      title="Everyone knows who’s bringing what."
      stage={
        <>
          <div className="mk-z1 absolute" style={{ left: 0, top: 20 }}>
            <MockWindow url="benchtalk.app/dashboard/team/k7m2q9r/rsvps/game/…" width={860} height={540} tilt={false}>
              <MockTeamHeader active="Schedule" />
              <CoachEvent />
            </MockWindow>
          </div>
          <MockPhone className="absolute top-[70px] right-0" style={{ transform: "rotate(4deg) scale(.74)", transformOrigin: "top right" }}>
            <FamilyGameCard />
          </MockPhone>
          <MockToast
            icon={ICON.check}
            tone="success"
            title="Isla’s family took snacks"
            detail="Saturday vs Lightning"
            style={{ left: "2%", top: 546 }}
            delay={1100}
          />
        </>
      }
    >
      <PanelText>
        Add the jobs a game needs, from the tent to the snacks, and let families take the open spots. Put people on the rest and remind them in one
        tap.
      </PanelText>
      <PanelWho coach="You, setting up the jobs" family="Families, volunteering" />
    </FeaturePanel>
  );
}

// A CSS entrance's delay. FeatureTabs remounts the open panel, so these replay on every tab.
const at = (ms: number) => ({ "--d": `${ms}ms` }) as CSSProperties;

function GameTile({ className, dateClassName }: { className: string; dateClassName: string }) {
  return (
    <div className={cx("flex shrink-0 flex-col items-center justify-center rounded-lg bg-game text-on-game", className)}>
      <span className="text-[10px] font-semibold">SAT</span>
      <span className={cx("font-display leading-none font-bold", dateClassName)}>7</span>
    </div>
  );
}

// ---------------------------------------------------------------------------
// Desktop: the game's event page, Jobs first

function Button({ primary = false, small = false, children }: { primary?: boolean; small?: boolean; children: ReactNode }) {
  return (
    <span
      className={cx(
        "inline-flex items-center gap-1.5 rounded-lg px-3.5 font-semibold whitespace-nowrap",
        small ? "h-7 text-xs" : "h-[34px] text-[13px]",
        primary ? "bg-primary text-on-primary" : "bg-surface text-primary shadow-[inset_0_0_0_1px_var(--color-line-strong)]"
      )}
    >
      {children}
    </span>
  );
}

type Job = { name: string; when: "Before" | "During" | "After"; people: string[]; spots: number };

const JOBS: Job[] = [
  { name: "Team tent", when: "Before", people: ["Ava & Leo’s family"], spots: 1 },
  { name: "Set up goals", when: "Before", people: ["Coach Dana", "Maya’s family"], spots: 2 },
  { name: "Water and ice", when: "During", people: ["Sofia’s family"], spots: 1 },
  { name: "Snacks", when: "After", people: ["Isla’s family"], spots: 1 },
  { name: "Take down goals", when: "After", people: [], spots: 2 },
];

function JobRow({ job, delay }: { job: Job; delay: number }) {
  const open = job.spots - job.people.length;
  return (
    <div className="mk-rise grid grid-cols-[1.3fr_.6fr_2fr_.7fr_auto] items-center gap-3 border-t border-line px-3.5 py-2.5" style={at(delay)}>
      <span className="text-[13px] font-semibold">{job.name}</span>
      <MockChip>{job.when}</MockChip>
      <span className="flex flex-wrap gap-[5px]">
        {job.people.map((person) => (
          <MockChip key={person} tone="primary" className="h-[22px]!">
            {person}
          </MockChip>
        ))}
        {open > 0 ? (
          <MockChip tone="warning" className="h-[22px]!">
            {open} open
          </MockChip>
        ) : null}
      </span>
      <span className="flex gap-[3px]">
        {Array.from({ length: job.spots }, (_, i) => {
          const filled = i < job.people.length;
          return (
            <span
              key={i}
              className={cx("h-1.5 flex-1 rounded-[3px]", filled ? "mk-wipe bg-success" : "bg-line")}
              style={filled ? at(delay + 350 + i * 120) : undefined}
            />
          );
        })}
      </span>
      {open > 0 ? (
        <Button small>Put someone on</Button>
      ) : (
        <span className="text-success">
          <Icon d={ICON.check} size={18} stroke={3} />
        </span>
      )}
    </div>
  );
}

function CoachEvent() {
  return (
    <div className="min-h-0 flex-1 overflow-hidden bg-canvas px-5 py-[18px]">
      <div className="flex items-center gap-3">
        <GameTile className="h-[51px] w-[46px]" dateClassName="text-[22px]" />
        <div className="flex flex-col gap-[3px]">
          <span className="font-display text-[26px] leading-none font-bold">vs Lightning</span>
          <span className="text-xs text-muted">Saturday, March 7 · 9:00 AM · Arrive by 8:30 · Field 4</span>
        </div>
        <span className="ml-auto flex gap-2">
          <Button>Remind people on jobs</Button>
          <Button primary>Ask families to sign up</Button>
        </span>
      </div>
      <MockCard className="mt-3.5 overflow-hidden rounded-xl!">
        <div className="flex items-center gap-2 px-3.5 py-[11px]">
          <span className="text-[13px] font-semibold">Jobs</span>
          <MockChip tone="success">5 of 7 spots filled</MockChip>
          <span className="ml-auto">
            <Button small>
              <Icon d={ICON.plus} size={13} />
              Add a job
            </Button>
          </span>
        </div>
        {JOBS.map((job, i) => (
          <JobRow key={job.name} job={job} delay={200 + i * 110} />
        ))}
      </MockCard>
      <MockCard className="mt-3 flex items-center rounded-xl! px-3.5 py-3">
        <span className="text-[13px] font-semibold">Who’s coming</span>
        <span className="ml-auto">
          <div className="flex w-[150px] flex-col items-end gap-[5px]">
            <span className="text-xs text-muted">
              <b className="text-ink">12 going</b> · 2 maybe
            </span>
            <div className="mk-wipe w-full" style={at(900)}>
              <MockRsvpBar going={75} maybe={12} no={6} />
            </div>
          </div>
        </span>
      </MockCard>
    </div>
  );
}

// ---------------------------------------------------------------------------
// Phone: a family's card for the game, with the jobs under the RSVP

function RsvpButton({ on = false, children }: { on?: boolean; children: ReactNode }) {
  return (
    <span
      className={cx(
        "flex h-9 flex-1 items-center justify-center rounded-[9px] text-[13px] font-semibold",
        on ? "bg-success text-on-primary" : "shadow-[inset_0_0_0_1px_var(--color-line-strong)]"
      )}
    >
      {children}
    </span>
  );
}

function PhoneJob({ name, detail, delay, action }: { name: string; detail: string; delay: number; action?: ReactNode }) {
  return (
    <div className="mk-rise flex items-center gap-2.5 border-t border-line px-3.5 py-[11px]" style={at(delay)}>
      <div className="min-w-0 flex-1">
        <div className="text-sm font-semibold">{name}</div>
        <div className="text-xs text-muted">{detail}</div>
      </div>
      {action}
    </div>
  );
}

// "I'll do it", with a tap ripple: a family taking the open spot
function TakeSpot() {
  return (
    <span className="relative">
      <span className="flex h-9 items-center rounded-[9px] bg-primary px-3.5 text-[13px] font-semibold text-on-primary">I’ll do it</span>
      <span className="mk-tap pointer-events-none absolute top-1/2 left-1/2 -mt-6 -ml-6 size-12 rounded-full border-2 border-primary/50 motion-reduce:hidden" />
    </span>
  );
}

function FamilyGameCard() {
  return (
    <div className="flex flex-col gap-3 px-4 pt-1.5">
      <div className="font-display text-[30px] leading-none font-bold">Schedule</div>
      <MockCard className="overflow-hidden">
        <div className="flex gap-3 p-3.5">
          <GameTile className="h-[53px] w-12" dateClassName="text-[23px]" />
          <div>
            <div className="text-[11px] font-semibold tracking-[.4px] text-game">GAME</div>
            <div className="text-[17px] font-semibold">vs Lightning</div>
            <div className="mt-0.5 text-xs text-muted">9:00 AM · Arrive by 8:30 · Field 4</div>
          </div>
        </div>
        <div className="flex gap-1.5 px-3.5 pb-3">
          <RsvpButton on>Going</RsvpButton>
          <RsvpButton>Maybe</RsvpButton>
          <RsvpButton>Can’t go</RsvpButton>
        </div>
        <div className="border-t border-line px-3.5 pt-2.5 pb-1 text-xs font-semibold text-muted">JOBS</div>
        <PhoneJob name="Team tent" detail="Before · You" delay={450} action={<span className="text-[13px] font-semibold text-primary">Can’t do it</span>} />
        <PhoneJob name="Snacks" detail="After · Isla’s family" delay={580} />
        <PhoneJob name="Set up goals" detail="Before · Coach Dana, Maya’s family" delay={710} />
        <PhoneJob name="Take down goals" detail="After · 2 spots open" delay={840} action={<TakeSpot />} />
      </MockCard>
    </div>
  );
}

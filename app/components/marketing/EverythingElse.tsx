import type { ReactNode } from "react";
import { cx } from "~/components/ui";
import { Band, Container, Eyebrow, Icon, ICON, Lede, SectionTitle } from "./primitives";
import { MockAvatar, MockCard, MockChip } from "./mock";
import { Reveal } from "./Reveal";

// "Everything else, handled.": eight smaller features as a bento grid, each with a little picture
export function EverythingElse() {
  return (
    <Band tone="surface">
      <Container>
        <Reveal>
          <Eyebrow>And the rest</Eyebrow>
          <SectionTitle>Everything else, handled.</SectionTitle>
          <div className="max-w-[620px]">
            <Lede>The jobs that used to live in spreadsheets, paper sign-up sheets and reply-all threads.</Lede>
          </div>
        </Reveal>
        <div className="mk-bento mt-12 grid grid-cols-4 gap-4">
          {TILES.map((tile, i) => (
            <Tile key={tile.title} index={i} {...tile} />
          ))}
        </div>
      </Container>
    </Band>
  );
}

type TileProps = { title: string; body: string; wide?: boolean; ai?: boolean; picture: ReactNode };

function Tile({ title, body, wide = false, ai = false, picture, index }: TileProps & { index: number }) {
  return (
    <Reveal
      delay={index * 70}
      className={cx("mk-bt flex min-h-[300px] flex-col gap-1.5 overflow-hidden rounded-[20px] bg-canvas p-[22px]", wide ? "col-span-2" : "col-span-1")}
    >
      <div aria-hidden className="flex min-h-[150px] flex-1 items-center justify-center">
        {picture}
      </div>
      <div className="flex items-center gap-2">
        <h3 className="m-0 text-[19px] font-semibold">{title}</h3>
        {ai ? <MockChip tone="primary">AI</MockChip> : null}
      </div>
      <p className="m-0 text-base leading-normal text-muted">{body}</p>
    </Reveal>
  );
}

const TILES: TileProps[] = [
  {
    title: "Forms, checked off",
    body: "Give families a to-do, like the code of conduct. See who's done at a glance.",
    wide: true,
    picture: <FormsGrid />,
  },
  { title: "Team photos, kept private", body: "A photo and video feed only the team can see.", picture: <Photos /> },
  { title: "No passwords", body: "Families sign in with a code from their email.", picture: <Code /> },
  { title: "In every calendar", body: "Games and practices land in their phone's calendar.", picture: <Calendar /> },
  {
    title: "Private by design",
    body: "A direct thread is between one coach and one family. Anyone can report a message, and staff can take it down.",
    wide: true,
    picture: <PrivateThread />,
  },
  { title: "AI assistant coach", body: "Say who's out and get a fair lineup.", ai: true, picture: <AiLineup /> },
  {
    title: "Share the load",
    body: "Invite an assistant coach or team manager to run the team with you.",
    wide: true,
    picture: <Staff />,
  },
  {
    title: "Import your roster",
    body: "Snap a photo of the league roster. The players are added for you.",
    wide: true,
    ai: true,
    picture: <RosterImport />,
  },
];

// ---------------------------------------------------------------------------
// The pictures

const FORM_ROWS: [string, boolean, boolean, boolean][] = [
  ["Ava & Leo", true, true, true],
  ["Maya", true, true, false],
  ["Sofia", true, false, false],
  ["Nora", true, true, true],
];

function FormsGrid() {
  const row = "grid grid-cols-[1.4fr_repeat(3,1fr)] items-center px-3.5";
  return (
    <MockCard className="w-full max-w-[460px] overflow-hidden rounded-[14px] text-[13px]">
      <div className={cx(row, "py-2.5 text-[11px] font-semibold text-subtle")}>
        <span>FAMILY</span>
        <span>Conduct</span>
        <span>Uniform</span>
        <span>Medical</span>
      </div>
      {FORM_ROWS.map(([family, ...done]) => (
        <div key={family} className={cx(row, "border-t border-line py-2")}>
          <span className="font-semibold">{family}</span>
          {done.map((d, i) => (
            <span key={i}>
              <Tick done={d} />
            </span>
          ))}
        </div>
      ))}
    </MockCard>
  );
}

function Tick({ done }: { done: boolean }) {
  return done ? (
    <span className="flex size-5 items-center justify-center rounded-full bg-success text-on-primary">
      <Icon d={ICON.check} size={12} stroke={3} />
    </span>
  ) : (
    <span className="flex size-5 rounded-full shadow-[inset_0_0_0_1.5px_var(--color-field)]" />
  );
}

function Photos() {
  // Stand-ins for photos: a token gradient each
  const tiles = ["from-pitch/40 to-pitch", "from-coral/40 to-coral", "from-primary/25 to-primary", "from-practice/30 to-practice"];
  return (
    <div className="grid w-full max-w-[230px] grid-cols-2 gap-1.5">
      {tiles.map((t) => (
        <span key={t} className={cx("aspect-square rounded-[10px] bg-linear-160", t)} />
      ))}
      <span className="col-span-full flex gap-2.5 text-xs text-muted">
        <b className="text-ink">14 likes</b>3 comments
      </span>
    </div>
  );
}

function Code() {
  return (
    <div className="flex w-full max-w-[240px] gap-[5px]">
      {["4", "8", "2", "9", "1", "3"].map((n, i) => (
        <span
          key={i}
          className="flex h-[46px] min-w-0 flex-[1_1_0] items-center justify-center rounded-lg bg-surface font-display text-[26px] font-bold shadow-[inset_0_0_0_1px_var(--color-field)]"
        >
          {n}
        </span>
      ))}
    </div>
  );
}

const GAME_DAYS = new Set([5, 12, 19, 26]);
const PRACTICE_DAYS = new Set([8, 10, 15, 17, 22, 24]);

function Calendar() {
  return (
    <MockCard className="w-full max-w-[250px] rounded-[14px] p-3">
      <div className="mb-2 text-[13px] font-semibold">March</div>
      <div className="grid grid-cols-7 gap-x-0.5 gap-y-1.5">
        {Array.from({ length: 28 }, (_, i) => i + 1).map((day) => (
          <span key={day} className="flex flex-col items-center gap-0.5 text-[11px] text-muted">
            {day}
            <span className={cx("h-1.5", GAME_DAYS.has(day) ? "w-1.5 rounded-full bg-game" : PRACTICE_DAYS.has(day) && "w-1.5 rounded-full bg-practice")} />
          </span>
        ))}
      </div>
    </MockCard>
  );
}

function PrivateThread() {
  return (
    <MockCard className="w-full max-w-[440px] overflow-hidden rounded-[14px]">
      <div className="flex items-center gap-2 border-b border-line px-3.5 py-2.5">
        <Icon d={ICON.lock} size={16} />
        <span className="text-[13px] font-semibold">Maya’s family</span>
        <span className="text-xs text-muted">Private with Coach Dana</span>
      </div>
      <div className="flex flex-col gap-2 px-3.5 py-3 text-[13px]">
        <span className="self-start rounded-[14px] bg-canvas px-3 py-2">Can Maya sit out the second half? Her knee is sore.</span>
        <span className="self-end rounded-[14px] bg-primary px-3 py-2 text-on-primary">Of course. Thanks for telling me.</span>
      </div>
      <div className="flex flex-wrap gap-1.5 px-3.5 pb-3">
        <MockChip tone="primary">Only you two can read this</MockChip>
        <MockChip>Report</MockChip>
        <MockChip>Block</MockChip>
      </div>
    </MockCard>
  );
}

const SPARKLE = "M12 3l2 6 6 2-6 2-2 6-2-6-6-2 6-2z";

function AiLineup() {
  return (
    <div className="flex w-full max-w-[280px] flex-col gap-2 text-[13px]">
      <div className="self-end rounded-2xl bg-primary px-3 py-[9px] text-on-primary">Maya and Leo are out today. Make all four quarters.</div>
      <MockCard className="flex gap-2 rounded-2xl px-3 py-[9px]">
        <span className="text-primary">
          <Icon d={SPARKLE} size={16} />
        </span>
        <span>Done. Everyone plays at least 3 quarters, and Sofia gets a turn in goal.</span>
      </MockCard>
    </div>
  );
}

const STAFF: { name: string; role: string; from: string; to: string }[] = [
  { name: "Dana Moore", role: "Coach", from: "from-primary", to: "to-game" },
  { name: "Sam Ortiz", role: "Assistant coach", from: "from-practice", to: "to-primary" },
  { name: "Jules Kim", role: "Team manager", from: "from-coral", to: "to-game" },
];

function Staff() {
  return (
    <MockCard className="w-full max-w-[420px] rounded-[14px] px-3.5 py-1.5">
      {STAFF.map((s) => (
        <div key={s.name} className="flex items-center gap-2.5 border-t border-line py-2">
          <MockAvatar from={s.from} to={s.to} size={30} />
          <span className="flex-1 text-sm font-semibold">{s.name}</span>
          <MockChip tone="primary">{s.role}</MockChip>
        </div>
      ))}
    </MockCard>
  );
}

function RosterImport() {
  return (
    <div className="flex w-full max-w-[480px] items-center gap-[18px]">
      <div className="box-border h-[180px] w-[150px] shrink-0 -rotate-6 rounded-md bg-surface p-3.5 shadow-[0_14px_30px_-12px_rgb(16_27_45/0.4)]">
        <div className="text-[10px] font-semibold text-muted">LEAGUE ROSTER</div>
        {[70, 55, 80, 62, 74, 50].map((w, i) => (
          <span key={i} className="mt-[9px] block h-[7px] rounded-[3px] bg-line-strong" style={{ width: `${w}%` }} />
        ))}
      </div>
      <span className="text-coral">
        <Icon d="M5 12h14M13 6l6 6-6 6" size={32} stroke={3} />
      </span>
      <MockCard className="flex-1 rounded-[14px] px-3 py-2">
        <div className="pb-1 text-[13px] font-semibold">16 players added</div>
        {[
          ["Ava Chen", "GK, CB"],
          ["Leo Rivera", "LM"],
          ["Maya Patel", "ST"],
        ].map(([name, pos]) => (
          <div key={name} className="flex items-center gap-2 border-t border-line py-1.5 text-[13px]">
            <span className="size-[22px] rounded-full bg-primary-soft" />
            <b>{name}</b>
            <span className="ml-auto text-muted">{pos}</span>
          </div>
        ))}
      </MockCard>
    </div>
  );
}

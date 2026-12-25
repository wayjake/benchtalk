import type { CSSProperties, ReactNode } from "react";
import { cx } from "~/components/ui";
import { BenchTalkTile } from "~/components/AppMark";
import { FeaturePanel, PanelText } from "../FeatureTabs";
import { MockAvatar, MockCard, MockChip, MockPhone, MockTeamHeader, MockToast, MockWindow, type MockTone } from "../mock";
import { Icon, ICON, PhoneIcon } from "../primitives";

// "Built to be quick" tab: the coach's Families page with the team code, and a push that
// opens a family's private thread on the phone. The panel remounts each time its tab opens,
// so the mk-rise / mk-pop entrances below replay then.

const delay = (ms: number) => ({ "--d": `${ms}ms` }) as CSSProperties;

export function SpeedPanel() {
  return (
    <FeaturePanel
      eyebrow="Built to be quick"
      title="Quick to join. Quick every time after."
      stage={
        <>
          <div className="mk-z1 absolute" style={{ left: 0, top: 20 }}>
            <CoachFamilies />
          </div>
          <MockPhone className="absolute right-0 top-[70px]" style={{ transform: "rotate(4deg) scale(.74)", transformOrigin: "top right" }}>
            <PushBanner />
            <FamilyThread />
          </MockPhone>
          <MockToast icon={ICON.check} title="Jen Martin joined" detail="Linked to Ava and Leo" style={{ left: "30%", top: 546 }} delay={900} />
        </>
      }
    >
      <PanelText>
        Families join with your team code and land linked to their own kids. From then on, a notification opens the right team and the right screen, with no
        spinner.
      </PanelText>
      <ul className="m-0 mt-[22px] flex list-none flex-col gap-2.5 p-0 text-sm font-semibold">
        <li className="flex items-center gap-2.5">
          <span className="flex size-8 items-center justify-center rounded-lg bg-primary-soft text-primary">
            <Icon d={ICON.laptop} />
          </span>
          You, sharing one code
        </li>
        <li className="flex items-center gap-2.5">
          <span className="flex size-8 items-center justify-center rounded-lg bg-coral-soft text-coral-ink">
            <PhoneIcon size={18} />
          </span>
          Families, straight from a push
        </li>
      </ul>
    </FeaturePanel>
  );
}

// ---------------------------------------------------------------------------
// Desktop: the coach's Families page

const FAMILIES: { initials: string; name: string; email: string; status: string; tone: MockTone }[] = [
  { initials: "AL", name: "Ava & Leo", email: "jen.martin@example.com", status: "Joined", tone: "success" },
  { initials: "MP", name: "Maya", email: "priya.patel@example.com", status: "Joined", tone: "success" },
  { initials: "SR", name: "Sofia", email: "rivera.family@example.com", status: "Joined", tone: "success" },
  { initials: "IK", name: "Isla", email: "kim.isla@example.com", status: "Invited", tone: "warning" },
  { initials: "ZB", name: "Zoe", email: "zoe.dad@example.com", status: "Email only", tone: "neutral" },
];

function CoachFamilies() {
  return (
    <MockWindow url="benchtalk.app/dashboard/team/k7m2q9r/families" width={860} height={540} tilt={false}>
      <MockTeamHeader active="Roster" />
      <div className="min-h-0 flex-1 overflow-hidden bg-canvas px-5 py-[18px]">
        <div className="flex items-center gap-2.5">
          <span className="font-display text-[28px] leading-none font-bold">Families</span>
          <MockChip tone="success">12 of 16 joined</MockChip>
          <span className="ml-auto flex gap-2">
            <WinButton>Edit families</WinButton>
            <WinButton primary>Invite families</WinButton>
          </span>
        </div>
        <div className="mt-3.5 grid grid-cols-[5fr_6fr] items-start gap-3.5">
          <TeamCodeCard />
          <MockCard className="overflow-hidden rounded-[12px]!">
            <div className="px-3.5 py-[11px] text-[13px] font-semibold">Players and their families</div>
            {FAMILIES.map((family, i) => (
              <div key={family.initials} className="mk-rise flex items-center gap-2.5 border-t border-line px-3.5 py-[9px]" style={delay(300 + i * 110)}>
                <MockAvatar initials={family.initials} from="from-primary" to="to-practice" size={28} className="text-[10px]!" />
                <div className="min-w-0 flex-1">
                  <div className="text-[13px] font-semibold">{family.name}</div>
                  <div className="text-xs text-muted">{family.email}</div>
                </div>
                <MockChip tone={family.tone}>{family.status}</MockChip>
              </div>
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

// The team code, one tile per character; the tiles pop in left to right as the panel opens
function TeamCodeCard() {
  return (
    <MockCard className="rounded-[12px]! p-4">
      <div className="text-[13px] font-semibold">Your team code</div>
      <div className="mt-2.5 flex gap-[5px]">
        {"K7M2Q9R".split("").map((char, i) => (
          <span
            key={i}
            className="mk-pop flex h-[46px] w-[34px] items-center justify-center rounded-lg bg-surface font-display text-[28px] font-bold shadow-[inset_0_0_0_1px_var(--color-line-strong)]"
            style={delay(150 + i * 70)}
          >
            {char}
          </span>
        ))}
      </div>
      <div className="mt-3 text-xs leading-[1.45] text-muted">Families who join with the email on their player are linked to their own kids. No approving, no matching.</div>
      <div className="mt-3 flex h-[34px] items-center rounded-lg bg-canvas px-2.5 text-xs text-muted">benchtalk.app/join/k7m2q9r</div>
      <div className="mt-2.5 flex gap-2">
        <WinButton primary>
          <Icon d="M8 8h11v11H8zM5 16V5h11" size={14} />
          Copy link
        </WinButton>
        <WinButton>Show QR code</WinButton>
      </div>
      <div className="mt-3.5 text-xs text-muted">Joined</div>
      <div className="mt-1.5 h-2 overflow-hidden rounded bg-surface-2">
        <div className="h-full w-3/4 bg-success" />
      </div>
    </MockCard>
  );
}

// ---------------------------------------------------------------------------
// Phone: a push slides in, is tapped, and has opened the family's private thread

function PushBanner() {
  return (
    <div className="mk-drop absolute top-11 right-2.5 left-2.5 z-30 flex items-start gap-2.5 rounded-[22px] bg-surface/97 px-3.5 py-3 shadow-[0_14px_34px_-10px_rgb(16_27_45/0.45),0_0_0_1px_rgb(16_27_45/0.06)]">
      <BenchTalkTile size={36} />
      <div className="min-w-0 flex-1">
        <div className="flex text-[13px] font-semibold">
          Thunder · Ava &amp; Leo’s family
          <span className="ml-auto text-xs font-normal text-subtle">now</span>
        </div>
        <div className="mt-0.5 text-[13px] leading-[1.35]">Jen Martin: Ava can bring the snacks that day if you still need someone.</div>
      </div>
      <span className="mk-tap absolute top-1/2 left-1/2 -mt-[22px] -ml-[22px] size-11 rounded-full bg-primary/25" />
    </div>
  );
}

function FamilyThread() {
  return (
    <>
      <div className="flex items-center gap-2.5 border-b border-line bg-surface px-4 pt-1.5 pb-3">
        <Icon d="M15 5l-7 7 7 7" stroke={2.4} className="text-primary" />
        <MockAvatar initials="AM" from="from-primary" to="to-practice" size={34} className="text-xs!" />
        <div className="min-w-0">
          <div className="text-[15px] font-semibold">Ava &amp; Leo's family</div>
          <div className="text-xs text-muted">Private with the coaches</div>
        </div>
      </div>
      <div className="flex flex-col gap-3 px-3.5 pt-3.5">
        <div className="self-center text-[11px] font-semibold text-subtle">Today</div>
        <Bubble from="them" meta="Jen Martin · 7:38 PM" wait={200}>
          Leo has the dentist Saturday morning. He'll be about 15 minutes late.
        </Bubble>
        <Bubble from="me" meta="Read 7:42 PM ✓✓" wait={350}>
          No problem, thanks for the heads up. He'll start in Q2.
        </Bubble>
        <Bubble from="them" meta="Jen Martin · 7:44 PM" wait={500}>
          Perfect. Ava can bring the snacks that day if you still need someone.
        </Bubble>
        <div className="mk-pop -mt-1.5 ml-1.5 flex gap-1 self-start" style={delay(800)}>
          <span className="flex items-center gap-1 rounded-[10px] bg-surface px-2 py-0.5 text-xs shadow-[0_0_0_1px_var(--color-line)]">
            <svg width="12" height="12" viewBox="0 0 24 24" className="fill-danger" aria-hidden>
              <path d="M12 21s-8-5.2-8-11.2A4.6 4.6 0 0 1 12 7a4.6 4.6 0 0 1 8 2.8C20 15.8 12 21 12 21z" />
            </svg>
            1
          </span>
        </div>
        <Bubble from="me" meta="Delivered ✓" wait={950}>
          You're the best. I'll put you down for snacks.
        </Bubble>
      </div>
      <div className="absolute inset-x-0 bottom-0 flex items-center gap-2 border-t border-line bg-surface px-3.5 pt-2.5 pb-[30px]">
        <div className="flex h-[38px] flex-1 items-center rounded-[19px] border border-field px-3.5 text-sm text-subtle">Message</div>
        <span className="flex size-[38px] items-center justify-center rounded-full bg-primary text-on-primary">
          <Icon d="M12 19V5M5 12l7-7 7 7" size={16} stroke={2.6} />
        </span>
      </div>
    </>
  );
}

// A chat bubble: theirs on the left in white with the name above, mine on the right in
// primary with the receipt below. Each rises in after the one before.
function Bubble({ from, meta, wait, children }: { from: "them" | "me"; meta: string; wait: number; children: ReactNode }) {
  const mine = from === "me";
  return (
    <div className={cx("mk-rise max-w-[82%]", mine ? "self-end" : "self-start")} style={delay(wait)}>
      {mine ? null : <div className="mb-[3px] ml-1 text-[11px] text-subtle">{meta}</div>}
      <div
        className={cx(
          "px-3 py-2.5 text-sm leading-[1.4]",
          mine
            ? "rounded-[16px_16px_4px_16px] bg-primary text-on-primary"
            : "rounded-[16px_16px_16px_4px] bg-surface shadow-[0_0_0_1px_rgb(223_228_234/0.7)]"
        )}
      >
        {children}
      </div>
      {mine ? <div className="mt-[3px] mr-1 text-right text-[11px] text-subtle">{meta}</div> : null}
    </div>
  );
}

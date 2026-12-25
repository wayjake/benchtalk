import type { CSSProperties, ReactNode } from "react";
import { cx } from "~/components/ui";
import { Band, Container, Eyebrow, Icon, ICON, Lede, SectionTitle } from "./primitives";
import { MockAvatar, MockChip, MockTeamHeader, MockWindow } from "./mock";
import { Reveal } from "./Reveal";

// "Drop the group text.": the mess of email, texts and group chats on one side, falling onto a
// pile, then the same conversation in BenchTalk's Messages sliding in beside it.
export function GroupTextSection() {
  return (
    <Band tone="coral">
      <Container>
        <Reveal className="max-w-[760px]">
          <Eyebrow>Messages</Eyebrow>
          <SectionTitle>Drop the group text.</SectionTitle>
          <Lede className="text-ink/80!">
            Email, texts and the parents' group chat become one place. Families without the app still get every message by email, and their replies land
            here.
          </Lede>
        </Reveal>
        <div className="mt-12 flex flex-wrap items-center gap-10">
          <Pile />
          <div className="mk-stage2 relative h-[580px] min-w-0 flex-[1_1_600px]">
            <Reveal kind="fade" delay={500} className="absolute top-[180px] -left-[120px]">
              <Swoop />
            </Reveal>
            <Reveal kind="right" delay={700} className="mk-z1 absolute top-2.5 left-[50px]">
              <MessagesWindow />
            </Reveal>
          </div>
        </div>
      </Container>
    </Band>
  );
}

// ---------------------------------------------------------------------------
// The pile: each card falls in turned a little further than where it lands

function Pile() {
  return (
    <div aria-hidden className="mk-pile relative h-[540px] flex-[0_0_400px] opacity-[.92] saturate-[.6]">
      <PileCard i={0} left={0} top={10} width={250} turn={-6} meta="Tom Rivera · Reply all · 23 messages">
        <div className="mt-[3px] font-semibold">Re: Re: Fwd: Saturday game??</div>
      </PileCard>
      <PileCard i={1} left={150} top={110} width={220} turn={5} meta="Thunder parents (43)">
        <div className="mt-1.5 rounded-[14px] bg-surface-2 px-2.5 py-2">Is practice cancelled??</div>
        <div className="mt-1.5 text-[11px] text-subtle">3 people are typing</div>
      </PileCard>
      <PileCard i={2} left={20} top={220} width={200} turn={-3} meta="Text from Dev">
        <div className="mt-1">which field is it again</div>
      </PileCard>
      <PileCard i={3} left={190} top={290} width={200} turn={-8} meta="Group chat">
        <div className="mt-1">Venmo me $85 for the ref fee</div>
      </PileCard>
      <PileCard i={4} left={0} top={380} width={240} turn={4} meta="Unread · 4 days ago">
        <div className="mt-[3px] font-semibold">Picture day info (please read!!)</div>
      </PileCard>
      <PileCard i={5} left={180} top={450} width={220} turn={6} meta="Voicemail · 0:48">
        <div className="mt-1">"Coach, it’s Leo’s mom, who has snacks…"</div>
      </PileCard>
    </div>
  );
}

function PileCard({ i, left, top, width, turn, meta, children }: { i: number; left: number; top: number; width: number; turn: number; meta: string; children: ReactNode }) {
  return (
    <Reveal
      kind="drop"
      delay={i * 110}
      className="absolute"
      style={{ left, top, width, rotate: `${turn}deg`, "--drop-turn": `${turn}deg` } as CSSProperties}
    >
      <div className="rounded-xl bg-surface px-3.5 py-3 text-[13px] text-ink shadow-[0_12px_30px_-12px_rgb(16_27_45/0.35),0_0_0_1px_rgb(16_27_45/0.06)]">
        <div className="text-[11px] text-subtle">{meta}</div>
        {children}
      </div>
    </Reveal>
  );
}

// The coral arrow from the pile to the window; hidden on narrow pages (mk-swoop)
function Swoop() {
  return (
    <svg className="mk-swoop h-40 w-[200px] overflow-visible" viewBox="0 0 200 160" aria-hidden>
      <path d="M 0 120 C 60 140, 90 40, 190 60" fill="none" className="stroke-coral" strokeWidth="22" strokeLinecap="round" />
      <path d="M 160 30 L 196 60 L 158 86" fill="none" className="stroke-coral" strokeWidth="22" strokeLinecap="round" strokeLinejoin="round" />
    </svg>
  );
}

// ---------------------------------------------------------------------------
// BenchTalk's Messages, with one family's private thread open

function MessagesWindow() {
  return (
    <MockWindow url="benchtalk.app/dashboard/team/k7m2q9r/messages" width={820} height={560} tilt={false}>
      <MockTeamHeader active="Messages" counts={{ Messages: 3 }} />
      <div className="flex min-h-0 flex-1 bg-canvas">
        <ThreadList />
        <Thread />
      </div>
    </MockWindow>
  );
}

function ThreadList() {
  return (
    <div className="flex w-[270px] shrink-0 flex-col border-r border-line bg-surface">
      <div className="flex items-center gap-2 px-3.5 py-3">
        <span className="font-display text-2xl leading-none font-bold">Messages</span>
        <span className="ml-auto inline-flex h-7 items-center rounded-lg bg-surface px-3.5 text-xs font-semibold whitespace-nowrap text-primary shadow-[inset_0_0_0_1px_var(--color-line-strong)]">
          New
        </span>
      </div>
      <ListLabel className="py-1">CHANNELS</ListLabel>
      <ThreadRow channel name="Team chat" time="7:02 PM" preview="Coach Sam: Bring both jerseys" unread={3} />
      <ThreadRow channel name="snacks-and-setup" time="Mon" preview="Ava & Leo’s family took snacks" />
      <ListLabel className="pt-2.5 pb-1">DIRECT MESSAGES</ListLabel>
      <ThreadRow name="Maya’s family" time="7:21 PM" preview="Great, thank you" email selected />
      <ThreadRow name="Ava & Leo’s family" time="6:40 PM" preview="We’ll bring the tent" />
      <ThreadRow name="Sofia’s family" time="Sun" preview="Thanks coach" />
    </div>
  );
}

function ListLabel({ className, children }: { className?: string; children: ReactNode }) {
  return <div className={cx("px-3.5 text-[11px] font-semibold text-subtle", className)}>{children}</div>;
}

function ThreadRow({
  name,
  time,
  preview,
  unread,
  channel = false,
  email = false,
  selected = false,
}: {
  name: string;
  time: string;
  preview: string;
  unread?: number;
  channel?: boolean;
  email?: boolean;
  selected?: boolean;
}) {
  return (
    <div className={cx("flex items-center gap-2.5 px-3.5 py-[9px]", selected && "bg-primary-soft")}>
      {channel ? (
        <span className="flex size-[30px] shrink-0 items-center justify-center rounded-lg bg-surface-2 font-semibold text-muted">#</span>
      ) : (
        <MockAvatar from="from-practice" to="to-primary" size={30} />
      )}
      <div className="min-w-0 flex-1">
        <div className="flex items-center gap-1.5">
          <span className="text-[13px] font-semibold">{name}</span>
          {email ? <MockChip>Email</MockChip> : null}
          <span className="ml-auto text-[11px] text-subtle">{time}</span>
        </div>
        <div className="truncate text-xs text-muted">{preview}</div>
      </div>
      {unread ? (
        <span className="flex h-[18px] min-w-[18px] items-center justify-center rounded-[9px] bg-primary text-[11px] font-semibold text-on-primary">{unread}</span>
      ) : null}
    </div>
  );
}

function Thread() {
  return (
    <div className="flex min-w-0 flex-1 flex-col">
      <div className="border-b border-line bg-surface px-4 py-3">
        <div className="text-sm font-semibold">Maya’s family</div>
        <div className="text-xs text-muted">Private with Coach Dana</div>
      </div>
      <div className="flex flex-1 flex-col gap-2.5 p-4">
        <Bubble meta="Priya Patel · by email · 7:04 PM">Is Saturday still on with the rain? We’re driving in from Oak Hills.</Bubble>
        <Bubble mine meta="7:12 PM · Read ✓✓">
          Still on. Field 4 drains well. Get there by 8:30 and bring a rain jacket.
        </Bubble>
        <Bubble meta="Priya Patel · 7:21 PM">Great, thank you</Bubble>
      </div>
      <div className="mx-4 mb-3.5 flex items-center gap-2.5 rounded-xl bg-surface py-2 pr-2 pl-3 shadow-[inset_0_0_0_1px_var(--color-field)]">
        <span className="flex-1 text-[13px] text-subtle">Write a message</span>
        <span className="flex items-center gap-1.5 text-xs text-muted">
          <span className="flex size-3.5 items-center justify-center rounded-[3px] bg-primary text-on-primary">
            <Icon d={ICON.check} size={10} stroke={3} />
          </span>
          Send by email
        </span>
        <span className="inline-flex h-[30px] items-center rounded-lg bg-primary px-3.5 text-xs font-semibold whitespace-nowrap text-on-primary">Send</span>
      </div>
    </div>
  );
}

function Bubble({ mine = false, meta, children }: { mine?: boolean; meta: string; children: ReactNode }) {
  return (
    <div className={cx("flex max-w-[70%] flex-col gap-[3px]", mine && "items-end self-end")}>
      <div
        className={cx(
          "rounded-2xl px-3 py-[9px] text-[13px] leading-[1.4]",
          mine ? "bg-primary text-on-primary" : "bg-surface text-ink shadow-[0_0_0_1px_rgb(223_228_234/0.7)]"
        )}
      >
        {children}
      </div>
      <span className="text-[11px] text-subtle">{meta}</span>
    </div>
  );
}

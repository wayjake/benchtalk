import type { CSSProperties, ReactNode } from "react";
import { cx } from "~/components/ui";
import { FeaturePanel, PanelText } from "../FeatureTabs";
import { MockAvatar, MockCard, MockPhone, MockTeamHeader, MockToast, MockWindow } from "../mock";
import { Icon, ICON } from "../primitives";

// "Messages" in the five-things rotor: the coach's channel view on the desktop, a thread on the phone.
export function MessagesPanel() {
  return (
    <FeaturePanel
      eyebrow="Messages"
      title="A team messenger that’s easy to use."
      stage={
        <>
          <div className="mk-z1 absolute" style={{ left: 0, top: 20 }}>
            <MockWindow url="benchtalk.app/dashboard/team/k7m2q9r/messages" width={860} height={540} tilt={false}>
              <MockTeamHeader active="Messages" counts={{ Messages: 2 }} />
              <div className="flex min-h-0 flex-1 bg-canvas">
                <ChannelList />
                <ChannelView />
              </div>
            </MockWindow>
          </div>
          <MockPhone className="absolute top-[70px] right-0" style={{ transform: "rotate(4deg) scale(.74)", transformOrigin: "top right" }}>
            <PhoneThread />
          </MockPhone>
          <MockToast
            icon={ICON.bell}
            tone="primary"
            title="Priya replied in a thread"
            detail="# tournament-travel · 4 replies"
            style={{ left: "26%", top: 546 }}
            delay={900}
          />
        </>
      }
    >
      <PanelText>
        Talk in channels like #tournament-travel, react to a message instead of replying, and keep side conversations in threads. Families pick it up
        without a tutorial.
      </PanelText>
    </FeaturePanel>
  );
}

// A CSS entrance's delay. FeatureTabs remounts the open panel, so these replay on every tab.
const at = (ms: number) => ({ "--d": `${ms}ms` }) as CSSProperties;

// ---------------------------------------------------------------------------
// People and reactions

const PEOPLE = {
  DM: ["from-primary", "to-game"],
  SO: ["from-primary-ink", "to-practice"],
  CR: ["from-pitch", "to-practice"],
  JM: ["from-practice", "to-primary"],
  PP: ["from-coral", "to-game"],
} as const;
type Initials = keyof typeof PEOPLE;

function Person({ who, size, text }: { who: Initials; size: number; text?: string }) {
  const [from, to] = PEOPLE[who];
  return <MockAvatar initials={who} from={from} to={to} size={size} className={text} />;
}

// The app's own reaction set is emoji (utils/reactions.ts), so the pills show them as the app does
function Reaction({ emoji, n, mine = false }: { emoji: string; n: number; mine?: boolean }) {
  return (
    <span
      className={cx(
        "inline-flex h-[22px] items-center gap-1 rounded-[11px] px-[7px] text-xs",
        mine
          ? "bg-primary-soft text-primary-ink shadow-[inset_0_0_0_1px_var(--color-primary)]"
          : "bg-surface text-muted shadow-[inset_0_0_0_1px_var(--color-line)]"
      )}
    >
      {emoji}
      <b className="font-semibold">{n}</b>
    </span>
  );
}

function Reactions({ className, children }: { className?: string; children: ReactNode }) {
  return <span className={cx("flex flex-wrap gap-1", className)}>{children}</span>;
}

// ---------------------------------------------------------------------------
// Desktop: channels and direct messages on the left, #tournament-travel open beside them

function OutlineButton({ size = "md", children }: { size?: "sm" | "md"; children: ReactNode }) {
  return (
    <span
      className={cx(
        "inline-flex h-7 items-center gap-1.5 rounded-lg bg-surface px-3.5 font-semibold whitespace-nowrap text-primary shadow-[inset_0_0_0_1px_var(--color-line-strong)]",
        size === "sm" ? "text-xs" : "text-[13px]"
      )}
    >
      {children}
    </span>
  );
}

function SectionLabel({ className, children }: { className?: string; children: ReactNode }) {
  return <div className={cx("px-3 text-[11px] font-semibold text-subtle", className)}>{children}</div>;
}

function ChannelGlyph({ active = false }: { active?: boolean }) {
  return (
    <span
      className={cx(
        "flex size-7 shrink-0 items-center justify-center rounded-lg font-semibold",
        active ? "bg-primary text-on-primary" : "bg-surface-2 text-muted"
      )}
    >
      #
    </span>
  );
}

function ListRow({
  icon,
  name,
  time,
  preview,
  active = false,
  unread,
}: {
  icon: ReactNode;
  name: string;
  time: string;
  preview: string;
  active?: boolean;
  unread?: number;
}) {
  return (
    <div className={cx("flex items-center gap-[9px] px-3 py-2", active && "bg-primary-soft")}>
      {icon}
      <div className="min-w-0 flex-1">
        <div className="flex gap-1.5">
          <span className="text-[13px] font-semibold">{name}</span>
          <span className="ml-auto text-[11px] text-subtle">{time}</span>
        </div>
        <div className="truncate text-xs text-muted">{preview}</div>
      </div>
      {unread ? (
        <span className="mk-pulse rounded-full text-primary">
          <span className="flex h-[18px] min-w-[18px] items-center justify-center rounded-full bg-primary text-[11px] font-semibold text-on-primary">
            {unread}
          </span>
        </span>
      ) : null}
    </div>
  );
}

function ChannelList() {
  return (
    <div className="w-[236px] shrink-0 border-r border-line bg-surface">
      <div className="flex items-center gap-2 p-3">
        <span className="font-display text-2xl leading-none font-bold">Messages</span>
        <span className="ml-auto flex gap-1.5">
          <OutlineButton>#</OutlineButton>
          <OutlineButton size="sm">New</OutlineButton>
        </span>
      </div>
      <SectionLabel className="pt-0.5 pb-1">CHANNELS</SectionLabel>
      <ListRow icon={<ChannelGlyph />} name="Team chat" time="7:02 PM" preview="Coach Sam: Bring both jerseys" unread={2} />
      <ListRow icon={<ChannelGlyph active />} name="tournament-travel" time="7:40 PM" preview="Priya: We’re in room 214" active />
      <ListRow icon={<ChannelGlyph />} name="snacks-and-setup" time="Mon" preview="Isla’s family took snacks" />
      <SectionLabel className="pt-2.5 pb-1">DIRECT MESSAGES</SectionLabel>
      <ListRow icon={<Person who="JM" size={28} text="text-[10px]!" />} name="Ava & Leo’s family" time="6:40 PM" preview="Perfect, thank you" />
      <ListRow icon={<Person who="PP" size={28} text="text-[10px]!" />} name="Maya’s family" time="Sun" preview="Great, thank you" />
    </div>
  );
}

function WindowMessage({ who, name, time, children, after }: { who: Initials; name: string; time: string; children: ReactNode; after?: ReactNode }) {
  return (
    <div className="flex gap-2.5">
      <Person who={who} size={30} />
      <div className="min-w-0 flex-1">
        <div className="text-[13px]">
          <b>{name}</b> <span className="text-[11px] text-subtle">{time}</span>
        </div>
        <div className="mt-0.5 text-[13px] leading-[1.45]">{children}</div>
        {after}
      </div>
    </div>
  );
}

// "4 replies" under a message, with the repliers' faces
function ThreadSummary() {
  return (
    <span className="mt-2 inline-flex items-center gap-2 rounded-[10px] bg-primary-soft py-[5px] pr-2.5 pl-[5px]">
      <span className="flex">
        <Person who="JM" size={20} text="text-[7px]!" />
        <span className="-ml-1.5">
          <Person who="PP" size={20} text="text-[7px]!" />
        </span>
        <span className="-ml-1.5">
          <Person who="CR" size={20} text="text-[7px]!" />
        </span>
      </span>
      <span className="text-xs font-semibold text-primary">4 replies</span>
      <span className="text-[11px] text-muted">Last 7:40 PM</span>
    </span>
  );
}

function ChannelView() {
  const messages = [
    <WindowMessage
      key="dana"
      who="DM"
      name="Coach Dana"
      time="6:12 PM"
      after={
        <>
          <Reactions className="mt-1.5">
            <Reaction emoji="👍" n={9} mine />
            <Reaction emoji="🎉" n={3} />
          </Reactions>
          <ThreadSummary />
        </>
      }
    >
      Hotel block at the Marriott closes Friday. Reply here once you’ve booked so we can plan rides.
    </WindowMessage>,
    <WindowMessage
      key="sam"
      who="SO"
      name="Coach Sam"
      time="6:30 PM"
      after={
        <Reactions className="mt-1.5">
          <Reaction emoji="❤️" n={6} />
        </Reactions>
      }
    >
      I can drive four kids up Saturday morning if anyone needs a seat.
    </WindowMessage>,
    <WindowMessage key="carmen" who="CR" name="Carmen Rivera" time="7:05 PM">
      Sofia needs a seat, thank you.
    </WindowMessage>,
  ];
  return (
    <div className="flex min-w-0 flex-1 flex-col">
      <div className="flex items-center gap-2.5 border-b border-line bg-surface px-4 py-2.5">
        <div>
          <div className="text-sm font-semibold"># tournament-travel</div>
          <div className="text-xs text-muted">Hotels and rides for the Presidents’ Day Cup · 14 families</div>
        </div>
      </div>
      <div className="flex flex-1 flex-col gap-3.5 px-4 py-3.5">
        {messages.map((message, i) => (
          <div key={message.key} className="mk-rise" style={at(200 + i * 160)}>
            {message}
          </div>
        ))}
      </div>
      <div className="mx-4 mb-3.5 flex h-10 items-center rounded-xl bg-surface px-3 text-[13px] text-subtle shadow-[inset_0_0_0_1px_var(--color-field)]">
        Message #tournament-travel
      </div>
    </div>
  );
}

// ---------------------------------------------------------------------------
// Phone: the thread under Coach Dana's message

function Reply({ who, name, time, children, reactions }: { who: Initials; name: string; time: string; children: ReactNode; reactions?: ReactNode }) {
  return (
    <div className="flex gap-2">
      <Person who={who} size={28} text="text-[10px]!" />
      <div className="min-w-0">
        <div className="mx-0.5 mb-[3px] text-[11px] text-subtle">
          <b className="text-ink">{name}</b> · {time}
        </div>
        <div className="rounded-[4px_16px_16px_16px] bg-surface px-3 py-[9px] text-sm leading-[1.4] shadow-[0_0_0_1px_rgb(223_228_234/0.7)]">{children}</div>
        {reactions ? <Reactions className="mt-1">{reactions}</Reactions> : null}
      </div>
    </div>
  );
}

function PhoneThread() {
  const replies = [
    <Reply key="jen" who="JM" name="Jen Martin" time="6:20 PM" reactions={<Reaction emoji="👍" n={2} />}>
      Booked, two nights.
    </Reply>,
    <Reply key="carmen" who="CR" name="Carmen Rivera" time="7:02 PM">
      Booked. Can Sofia ride with Coach Sam?
    </Reply>,
    <Reply
      key="priya"
      who="PP"
      name="Priya Patel"
      time="7:40 PM"
      reactions={
        <>
          <Reaction emoji="❤️" n={5} />
          <Reaction emoji="🎉" n={2} />
        </>
      }
    >
      We’re in room 214. Happy to host the team dinner.
    </Reply>,
  ];
  return (
    <>
      <div className="flex items-center gap-2.5 border-b border-line bg-surface px-4 pt-1.5 pb-3">
        <span className="text-primary">
          <Icon d="M15 5l-7 7 7 7" size={20} stroke={2.4} />
        </span>
        <div>
          <div className="text-base font-semibold">Thread</div>
          <div className="text-xs text-muted"># tournament-travel</div>
        </div>
      </div>
      <div className="flex flex-col gap-3 p-3.5">
        <MockCard className="rounded-2xl! p-3">
          <div className="flex gap-2.5">
            <Person who="DM" size={32} text="text-xs!" />
            <div className="min-w-0 flex-1">
              <div className="text-[13px]">
                <b>Coach Dana</b> <span className="text-[11px] text-subtle">6:12 PM</span>
              </div>
              <div className="mt-0.5 text-[13px] leading-[1.45]">
                Hotel block at the Marriott closes Friday. Reply here once you’ve booked so we can plan rides.
              </div>
              <Reactions className="mt-2">
                <Reaction emoji="👍" n={9} mine />
                <Reaction emoji="🎉" n={3} />
              </Reactions>
            </div>
          </div>
        </MockCard>
        <div className="flex items-center gap-2 text-xs font-semibold text-muted">
          <span className="h-px flex-1 bg-line" />4 replies
          <span className="h-px flex-1 bg-line" />
        </div>
        {replies.map((reply, i) => (
          <div key={reply.key} className="mk-rise" style={at(500 + i * 220)}>
            {reply}
          </div>
        ))}
      </div>
      <div className="absolute right-3 bottom-[26px] left-3 flex h-11 items-center rounded-[22px] bg-surface px-4 text-sm text-subtle shadow-[inset_0_0_0_1px_var(--color-field)]">
        Reply in thread
      </div>
    </>
  );
}

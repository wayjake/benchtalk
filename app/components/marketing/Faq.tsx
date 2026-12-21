import { useState } from "react";
import { Band, Container, Eyebrow, Icon, ICON, SectionTitle } from "./primitives";
import { Reveal } from "./Reveal";

const QUESTIONS = [
  {
    q: "Is it really free?",
    a: "Yes. Everything it takes to run a team is free, and everything families touch stays free for good. Pro adds the coach’s power tools for $39 a team per three-month season, or $79 a year.",
  },
  { q: "Who pays for Pro?", a: "Pro is bought per team, by any coach on its staff, from the team’s settings on the web. Families never pay BenchTalk anything." },
  { q: "Do families need the app?", a: "No. They can use the iPhone app, or sign in from their email in any browser. Android is coming soon." },
  { q: "Does it work on my computer?", a: "Yes. Everything works in any browser, and the big screen is the easiest place to plan a season." },
  { q: "What if a family never signs up?", a: "They still get your messages and announcements by email. Their replies land in their private thread with you." },
  {
    q: "Who can see my messages?",
    a: "The team chat is for the staff and every family on the app. A direct message is only for that family and that coach.",
  },
  { q: "How do families pay?", a: "With Venmo or Zelle, straight to you, and BenchTalk keeps track of who’s paid. It never touches the money." },
];

export function Faq() {
  return (
    <Band tone="surface" id="faq">
      <Container className="flex flex-wrap gap-x-16 gap-y-8">
        <Reveal className="flex-[1_1_320px]">
          <Eyebrow>Questions</Eyebrow>
          <SectionTitle>Questions coaches ask</SectionTitle>
        </Reveal>
        <div className="min-w-0 flex-[2_1_520px] border-b border-line">
          {QUESTIONS.map((item, i) => (
            <Reveal key={item.q} delay={i * 60}>
              <FaqItem {...item} defaultOpen={i === 0} />
            </Reveal>
          ))}
        </div>
      </Container>
    </Band>
  );
}

function FaqItem({ q, a, defaultOpen }: { q: string; a: string; defaultOpen: boolean }) {
  // Remounting the answer on every open replays its fade-in, which a details element that only
  // hides its content (::details-content) wouldn't do by itself
  const [opens, setOpens] = useState(0);
  return (
    <details open={defaultOpen} className="group border-t border-line py-[18px]" onToggle={(e) => e.currentTarget.open && setOpens((n) => n + 1)}>
      <summary className="flex min-h-11 cursor-pointer list-none items-center gap-4 py-1 text-xl font-semibold focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary [&::-webkit-details-marker]:hidden">
        <span className="flex-1">{q}</span>
        <span className="flex size-9 shrink-0 items-center justify-center rounded-full bg-surface-2 text-ink transition-transform duration-300 group-open:rotate-45">
          <Icon d={ICON.plus} size={18} stroke={2.2} />
        </span>
      </summary>
      <p key={opens} className="mk-panel-in mt-2 mr-[52px] mb-1 text-[17px] leading-[1.55] text-muted">
        {a}
      </p>
    </details>
  );
}

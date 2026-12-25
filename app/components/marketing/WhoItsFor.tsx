import { Band, Container, Eyebrow, Icon } from "./primitives";
import { Reveal } from "./Reveal";

// "Who it's for": four big rows, each a link to where that kind of person starts
const ROWS = [
  { title: "Coaches", body: "Run the schedule, families and fees without a second job.", href: "/start" },
  { title: "Families", body: "Everything about the team on one phone. No passwords to remember.", href: "/start" },
  { title: "Adult teams", body: "Every player gets the app, answers for themselves and pays their own share.", href: "/start" },
  { title: "Leagues and clubs", body: "Bringing every team in your club? Tell us and we’ll help you set up.", href: "/clubs" },
];

export function WhoItsFor() {
  return (
    <Band tone="surface" id="who" className="pt-24 pb-[72px]">
      <Container>
        <Reveal kind="fade">
          <Eyebrow>Who it's for</Eyebrow>
        </Reveal>
        <div className="mt-5 border-b border-line">
          {ROWS.map((row, i) => (
            <Reveal key={row.title} kind="left" delay={i * 90}>
              <BigRow {...row} />
            </Reveal>
          ))}
        </div>
      </Container>
    </Band>
  );
}

function BigRow({ title, body, href }: { title: string; body: string; href: string }) {
  return (
    <a
      href={href}
      className="group flex flex-wrap items-center gap-x-8 gap-y-2 border-t border-line py-[26px] text-ink no-underline hover:text-ink focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary"
    >
      <span className="flex-[1_1_420px] font-display text-[clamp(44px,6cqw,88px)] leading-[.95] font-bold tracking-[-1.6px] transition-colors duration-200 group-hover:text-primary">
        {title}
      </span>
      <span className="max-w-[400px] flex-[1_1_300px] text-[17px] leading-normal text-muted">{body}</span>
      <span className="flex size-[52px] shrink-0 items-center justify-center rounded-full text-primary shadow-[inset_0_0_0_1px_var(--color-line-strong)] transition-colors duration-200 group-hover:bg-primary-soft">
        <span className="flex transition-transform duration-200 group-hover:translate-x-1">
          <Icon d="M5 12h14M13 6l6 6-6 6" size={22} stroke={2.2} />
        </span>
      </span>
    </a>
  );
}

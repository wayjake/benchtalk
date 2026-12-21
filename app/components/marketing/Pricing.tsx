import { Band, Container, Eyebrow, Icon, ICON, PrimaryCta } from "./primitives";
import { MockCard, MockChip } from "./mock";
import { Reveal } from "./Reveal";

const INCLUDED = [
  "Unlimited teams and families",
  "Games, practices and RSVPs",
  "Team chat, channels and private threads",
  "Announcements with read tracking",
  "Fees, invoices, Venmo and Zelle",
  "To-dos, jobs and tournaments",
  "Lineups and game day",
  "The iPhone app",
];

// Pricing: a very big "Free." with a coral underline, and what's included beside it
export function Pricing({ startHref }: { startHref: string }) {
  return (
    <Band tone="canvas" id="pricing">
      <Container className="flex flex-wrap items-center gap-12">
        <div className="min-w-0 flex-[1_1_420px]">
          <Reveal kind="fade">
            <Eyebrow>Pricing</Eyebrow>
          </Reveal>
          <Reveal kind="scale" delay={100} className="relative mt-1.5 inline-block font-display text-[clamp(140px,15cqw,220px)] leading-[.85] font-bold tracking-[-5px]">
            {/* Preflight makes headings inherit size and weight; the underline's em sizes need them here */}
            <h2 className="m-0">Free.</h2>
            <svg className="absolute -bottom-[0.2em] -left-[4%] h-[.32em] w-[108%]" viewBox="0 0 200 24" preserveAspectRatio="none" aria-hidden>
              <path d="M4 16 C 50 4, 120 2, 196 12" fill="none" className="stroke-coral" strokeWidth="7" strokeLinecap="round" />
            </svg>
          </Reveal>
          <Reveal delay={250}>
            <p className="relative z-[1] mt-[30px] mb-0 max-w-[460px] text-xl leading-[1.45] text-muted">
              Everything it takes to run a team costs nothing. No plans, no trial, no card.
            </p>
            <PrimaryCta href={startHref} className="mt-7">
              Start free
            </PrimaryCta>
          </Reveal>
        </div>
        <div className="flex min-w-0 flex-[1_1_440px] flex-col gap-4">
          <Reveal delay={150}>
            <MockCard className="rounded-[20px] p-7">
              <h3 className="m-0 text-lg font-semibold">Included for every team</h3>
              <ul className="mt-[18px] mb-0 grid list-none grid-cols-[repeat(auto-fit,minmax(220px,1fr))] gap-x-5 gap-y-3 p-0">
                {INCLUDED.map((item, i) => (
                  <Reveal as="li" key={item} kind="fade" delay={300 + i * 60} className="flex items-start gap-2.5 text-base">
                    <span className="mt-0.5 text-success">
                      <Icon d={ICON.check} size={18} stroke={2.6} />
                    </span>
                    {item}
                  </Reveal>
                ))}
              </ul>
            </MockCard>
          </Reveal>
          <Reveal delay={250}>
            <MockCard className="flex flex-wrap items-center gap-x-6 gap-y-3 rounded-[20px] px-7 py-6">
              <div className="flex-[1_1_260px]">
                <div className="flex items-center gap-2">
                  <h3 className="m-0 text-lg font-semibold">AI features</h3>
                  <MockChip>Optional</MockChip>
                </div>
                <p className="mt-1.5 mb-0 text-base leading-normal text-muted">
                  Pay as you go for the AI assistant coach and roster import. Credits cost what the model costs us, plus 50%.
                </p>
              </div>
              <span className="font-display text-4xl leading-none font-bold">Pay as you go</span>
            </MockCard>
          </Reveal>
        </div>
      </Container>
    </Band>
  );
}

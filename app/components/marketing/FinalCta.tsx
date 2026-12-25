import { Container, AppStoreBadge, ArrowIcon } from "./primitives";
import { Reveal, useInView } from "./Reveal";
import { useRef } from "react";
import { cx } from "~/components/ui";
import { MARK_PATH } from "~/components/AppMark";

// "Ready for the season?": the primary band at the bottom of the page. The coral swoosh wipes
// across as it comes into view.
export function FinalCta({ startHref, signedIn }: { startHref: string; signedIn: boolean }) {
  const ref = useRef<HTMLElement>(null);
  const inView = useInView(ref);
  return (
    <section ref={ref} className="relative overflow-hidden bg-primary text-on-primary">
      <svg aria-hidden className={cx("absolute inset-0 h-full w-full", inView ? "mk-wipe" : "opacity-0 motion-reduce:opacity-100")} viewBox="0 0 1000 500" preserveAspectRatio="none">
        <path className="stroke-coral" d="M -60 450 C 200 560, 560 520, 780 470 C 920 440, 960 300, 1070 120" fill="none" strokeWidth="56" vectorEffect="non-scaling-stroke" />
      </svg>
      <Container className="flex flex-col items-center py-28 text-center">
        <Reveal kind="scale">
          {/* The logo tile reversed: primary bench on white */}
          <svg width="64" height="64" viewBox="0 0 64 64" aria-hidden className="mk-bob">
            <rect width="64" height="64" rx="16" className="fill-surface" />
            <path className="fill-primary" fillRule="evenodd" transform="translate(6.779 6.385) scale(0.788)" d={MARK_PATH} />
          </svg>
        </Reveal>
        <Reveal as="h2" delay={100} className="mt-6 mb-0 font-display text-[clamp(56px,7cqw,104px)] leading-[.9] font-bold tracking-[-2px]">
          Ready for the season?
        </Reveal>
        <Reveal as="p" delay={200} className="mt-[18px] mb-0 max-w-[520px] text-xl leading-[1.45]">
          Set up your team in a few minutes. Families join from the invite you send.
        </Reveal>
        <Reveal delay={300} className="mt-8 flex flex-wrap justify-center gap-3">
          <AppStoreBadge />
          <a
            href={startHref}
            className="group inline-flex h-[54px] items-center gap-2 rounded-[10px] bg-surface px-[22px] text-[17px] font-semibold text-primary-ink no-underline transition duration-200 hover:-translate-y-0.5 hover:text-primary-ink active:scale-[0.97] focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-on-primary"
          >
            {signedIn ? "Go to your team" : "Start free on the web"}
            <span className="transition-transform duration-200 group-hover:translate-x-1">
              <ArrowIcon />
            </span>
          </a>
        </Reveal>
        <Reveal as="p" delay={400} className="mt-[18px] mb-0 text-[15px]">
          Coming soon to Android.
        </Reveal>
      </Container>
    </section>
  );
}

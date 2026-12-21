import type { CSSProperties } from "react";
import { AppStoreBadge, Container, Icon, ICON, PrimaryCta } from "./primitives";
import { HeroStage } from "./HeroStage";
import { NAV_HEIGHT } from "./MarketingNav";

// The landing page's first screen. Everything here animates on load with CSS (mk-rise and
// friends), so it plays before hydration; the delays stagger it top to bottom, then the
// mock-ups swing in.
export function Hero({ startHref, signedIn }: { startHref: string; signedIn: boolean }) {
  return (
    <section aria-label="BenchTalk" className="relative overflow-hidden bg-canvas" style={{ paddingTop: `calc(${NAV_HEIGHT}px + var(--safe-top))` }}>
      {/* The coral sun and the swoosh under the mock-ups */}
      <div aria-hidden className="mk-grow absolute top-[60px] right-[-14%] aspect-square w-[62%] rounded-full bg-coral-soft" style={d(100)} />
      {/* A wipe rather than a stroke draw: dash lengths don't survive non-scaling-stroke */}
      <svg aria-hidden className="mk-wipe absolute inset-0 h-full w-full" style={d(500)} viewBox="0 0 1000 800" preserveAspectRatio="none">
        <path
          className="stroke-coral"
          d="M 420 860 C 470 640, 600 640, 700 700 C 820 770, 900 520, 1080 470"
          fill="none"
          strokeWidth="56"
          strokeLinecap="round"
          vectorEffect="non-scaling-stroke"
        />
      </svg>

      <Container className="flex flex-wrap items-center gap-x-10 gap-y-8 pt-10 pb-[72px]">
        <div className="min-w-0 flex-[0_1_540px]">
          <p className="mk-rise m-0 text-[15px] font-semibold text-coral-ink" style={d(100)}>
            For volunteer coaches
          </p>
          <h1 className="mk-rise mt-3.5 mb-0 font-display text-[clamp(60px,7.4cqw,108px)] leading-[.9] font-bold tracking-[-2px]" style={d(180)}>
            Coaching is the fun part. The{" "}
            <span className="relative inline-block">
              admin
              <svg aria-hidden className="absolute bottom-[-0.2em] left-[-4%] h-[.32em] w-[108%]" viewBox="0 0 200 24" preserveAspectRatio="none">
                <path className="mk-draw stroke-coral" style={d(900)} pathLength={1} d="M4 16 C 50 4, 120 2, 196 12" fill="none" strokeWidth="7" strokeLinecap="round" />
              </svg>
            </span>{" "}
            isn't.
          </h1>
          <p className="mk-rise mt-4 mb-0 max-w-[500px] text-xl leading-[1.45] text-muted" style={d(300)}>
            Schedule, RSVPs, family messages and team fees in one place. Plan it on your laptop, run it from your phone.
          </p>
          <div className="mk-rise mt-8 flex flex-wrap items-center gap-3" style={d(400)}>
            <AppStoreBadge />
            <PrimaryCta href={startHref}>{signedIn ? "Go to your team" : "Start free on the web"}</PrimaryCta>
          </div>
          <div className="mk-rise mt-5 flex flex-wrap gap-x-[18px] gap-y-2 text-sm text-muted" style={d(500)}>
            <Fact icon="M8 3h8a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2zM11 18h2">iPhone app</Fact>
            <Fact icon={ICON.laptop}>Any browser</Fact>
            <Fact icon={ICON.clock}>Android coming soon</Fact>
          </div>
        </div>
        <HeroStage />
      </Container>
    </section>
  );
}

function Fact({ icon, children }: { icon: string; children: string }) {
  return (
    <span className="inline-flex items-center gap-1.5">
      <Icon d={icon} size={16} />
      {children}
    </span>
  );
}

function d(ms: number) {
  return { "--d": `${ms}ms` } as CSSProperties;
}

import { useRef, useState, type ReactNode } from "react";
import { cx } from "~/components/ui";
import { useInView } from "./Reveal";

// Tabs that move on by themselves: the selected tab's bar fills over `seconds`, and when it's
// full the next tab opens. Hovering or focusing the section pauses it, and it only runs while
// on screen. With Reduce Motion the bar never runs (marketing.css), so only a tap moves it.
export type FeatureTab = { id: string; name: string; label: string; panel: ReactNode };

export function FeatureTabs({ tabs, label, seconds = 8 }: { tabs: FeatureTab[]; label: string; seconds?: number }) {
  const [current, setCurrent] = useState(0);
  // Bumped on every change so a tab picked again restarts its bar
  const [turn, setTurn] = useState(0);
  const ref = useRef<HTMLDivElement>(null);
  const onScreen = useInView(ref, "0px 0px -25% 0px");

  function pick(i: number) {
    setCurrent((i + tabs.length) % tabs.length);
    setTurn((t) => t + 1);
  }

  return (
    <div ref={ref} className="mk-rotor" data-paused={onScreen ? undefined : ""}>
      <div
        role="tablist"
        aria-label={label}
        className="mt-10 flex flex-wrap gap-2"
        onKeyDown={(e) => {
          if (e.key === "ArrowRight" || e.key === "ArrowLeft") {
            e.preventDefault();
            const next = current + (e.key === "ArrowRight" ? 1 : -1);
            pick(next);
            const buttons = e.currentTarget.querySelectorAll<HTMLButtonElement>("[role=tab]");
            buttons[(next + tabs.length) % tabs.length]?.focus();
          }
        }}
      >
        {tabs.map((tab, i) => {
          const on = i === current;
          return (
            <button
              key={tab.id}
              type="button"
              role="tab"
              id={`tab-${tab.id}`}
              aria-selected={on}
              aria-controls={`panel-${tab.id}`}
              tabIndex={on ? 0 : -1}
              onClick={() => pick(i)}
              className={cx(
                "mk-tab relative flex min-h-16 flex-[1_1_150px] cursor-pointer flex-col gap-0.5 overflow-hidden rounded-xl border-0 px-4 py-2.5 text-left font-sans transition-[background-color,color,box-shadow,transform] duration-300 active:scale-[0.98]",
                on
                  ? "bg-primary text-on-primary shadow-[0_10px_24px_-10px_rgb(34_81_196/0.6)]"
                  : "bg-canvas text-ink shadow-[inset_0_0_0_1px_var(--color-line)] hover:brightness-[.97]"
              )}
            >
              <span className="mk-tab-name font-display text-2xl leading-none font-bold">{tab.name}</span>
              <span className="mk-tab-label text-[13px] font-semibold opacity-85">{tab.label}</span>
              {on ? (
                <span
                  key={turn}
                  aria-hidden
                  className="mk-progress absolute inset-x-0 bottom-0 h-1 bg-on-primary/80"
                  style={{ "--dur": `${seconds}s` } as React.CSSProperties}
                  onAnimationEnd={() => pick(i + 1)}
                />
              ) : null}
            </button>
          );
        })}
      </div>

      {/* Every panel stays in the page (stacked in one grid cell, so the height never jumps);
          only the selected one shows. */}
      <div className="mt-10 grid">
        {tabs.map((tab, i) => {
          const on = i === current;
          return (
            <div
              key={on ? `${tab.id}-${turn}` : tab.id}
              id={`panel-${tab.id}`}
              role="tabpanel"
              aria-labelledby={`tab-${tab.id}`}
              inert={!on}
              className={cx("[grid-area:1/1]", on ? "mk-panel-in" : "invisible opacity-0")}
            >
              {tab.panel}
            </div>
          );
        })}
      </div>
    </div>
  );
}

// One panel: the words on the left, the mock-up stage on the right (a desktop window with a
// phone in front of it, in the design). `stage` is drawn at full size inside a 600px-tall box.
export function FeaturePanel({
  eyebrow,
  title,
  children,
  stage,
}: {
  eyebrow: string;
  title: string;
  /** The paragraph, and anything under it (a short list) */
  children: ReactNode;
  stage: ReactNode;
}) {
  return (
    <div className="flex flex-wrap items-center gap-x-12 gap-y-8">
      <div className="min-w-0 flex-[0_1_340px]">
        <p className="m-0 text-[15px] font-semibold text-muted">{eyebrow}</p>
        <h3 className="mt-2.5 mb-0 font-display text-[clamp(40px,3.8cqw,54px)] leading-[.95] font-bold tracking-[-1.2px]">{title}</h3>
        {children}
      </div>
      <div className="mk-stage relative h-[600px] min-w-0 flex-[1_1_700px]">{stage}</div>
    </div>
  );
}

export function PanelText({ children }: { children: ReactNode }) {
  return <p className="mt-3.5 mb-0 text-lg leading-normal text-muted">{children}</p>;
}

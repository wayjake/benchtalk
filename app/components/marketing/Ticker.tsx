// A week of team updates, scrolling past on a dark band. The list is drawn twice so the loop
// joins up (the animation moves it by half). Hovering pauses it; Reduce Motion stops it.
const UPDATES = [
  "Sat 9:00 AM · vs Lightning · 12 going",
  "Picture day · 14 of 16 got it",
  "Ref fees · 11 of 16 paid",
  "Thursday practice moved to Field 4 · every family told",
  "Snacks · Ava & Leo’s family",
  "Tue 5:30 PM · practice · 14 going",
  "Presidents Day Cup · 4 games · 3 days",
];

export function Ticker() {
  return (
    <div role="marquee" aria-label="A week of team updates" className="mk-ticker-wrap mk-fade flex h-16 items-center overflow-hidden bg-ink text-on-primary" style={{ "--d": "900ms" } as React.CSSProperties}>
      <div className="mk-ticker flex w-max font-display text-[26px] font-bold whitespace-nowrap">
        {[0, 1].map((copy) => (
          <div key={copy} className="flex" aria-hidden={copy === 1 || undefined}>
            {UPDATES.map((update) => (
              <span key={update} className="inline-flex items-center gap-7 pr-7">
                <span>{update}</span>
                <span className="size-2.5 rounded-full bg-coral" />
              </span>
            ))}
          </div>
        ))}
      </div>
    </div>
  );
}

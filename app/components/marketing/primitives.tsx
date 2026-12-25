import type { ComponentProps, CSSProperties, ReactNode } from "react";
import { cx } from "~/components/ui";

// Building blocks of the marketing pages (routes/marketing.tsx and its children).
// Sizes follow the design canvas "BenchTalk marketing site"; colors are app.css tokens.

// The iPhone app's App Store page. Null until it's live, and then every badge shows "coming soon".
export const APP_STORE_URL: string | null = null;

export function Container({ className, ...props }: ComponentProps<"div">) {
  return <div className={cx("relative mx-auto box-border w-full max-w-[1240px] px-6", className)} {...props} />;
}

export function Eyebrow({ className, children, tone = "coral" }: { className?: string; children: ReactNode; tone?: "coral" | "muted" | "inverse" }) {
  const color = tone === "coral" ? "text-coral-ink" : tone === "muted" ? "text-muted" : "text-on-primary/85";
  return <p className={cx("m-0 text-[15px] font-semibold", color, className)}>{children}</p>;
}

// Section heading: 44–68px display type that follows the page's width
export function SectionTitle({ as: Tag = "h2", className, children }: { as?: "h2" | "h3"; className?: string; children: ReactNode }) {
  return (
    <Tag className={cx("mt-2.5 mb-0 font-display text-[clamp(44px,5cqw,68px)] leading-[.95] font-bold tracking-[-1.4px] text-balance", className)}>
      {children}
    </Tag>
  );
}

export function Lede({ className, children }: { className?: string; children: ReactNode }) {
  return <p className={cx("mt-4 mb-0 max-w-[680px] text-xl leading-[1.45] text-muted", className)}>{children}</p>;
}

// A section band: full-width background, 96px of room above and below
export function Band({ tone = "surface", className, children, ...props }: ComponentProps<"section"> & { tone?: "surface" | "canvas" | "coral" | "primary" | "ink" }) {
  const bg = {
    surface: "bg-surface",
    canvas: "bg-canvas",
    coral: "bg-coral-soft",
    primary: "bg-primary text-on-primary",
    ink: "bg-ink text-on-primary",
  }[tone];
  return (
    <section className={cx("relative overflow-hidden py-24", bg, className)} {...props}>
      {children}
    </section>
  );
}

export function ArrowIcon({ size = 18 }: { size?: number }) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round" aria-hidden>
      <path d="M5 12h14M13 6l6 6-6 6" />
    </svg>
  );
}

export function PhoneIcon({ size = 16 }: { size?: number }) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden>
      <path d="M8 3h8a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2zM11 18h2" />
    </svg>
  );
}

// The big primary call to action: "Start free on the web" and friends
export function PrimaryCta({
  href,
  children,
  inverse = false,
  className,
  style,
}: {
  href: string;
  children: ReactNode;
  /** White on a primary band */
  inverse?: boolean;
  className?: string;
  style?: CSSProperties;
}) {
  return (
    <a
      href={href}
      style={style}
      className={cx(
        "group inline-flex h-[54px] items-center gap-2 rounded-[10px] px-[22px] text-[17px] font-semibold no-underline shadow-[0_10px_24px_-10px_rgb(34_81_196/0.6)] transition duration-200 hover:-translate-y-0.5 active:scale-[0.97]",
        inverse ? "bg-surface text-primary hover:text-primary-hover" : "bg-primary text-on-primary hover:bg-primary-hover hover:text-on-primary",
        className
      )}
    >
      {children}
      <span className="transition-transform duration-200 group-hover:translate-x-1">
        <ArrowIcon />
      </span>
    </a>
  );
}

// "Download on the App Store", or "iPhone app coming soon" until APP_STORE_URL is set.
// Black is Apple's badge color, so it's the ink token here, not a status or action color.
export function AppStoreBadge({ size = "md", className, style }: { size?: "md" | "sm"; className?: string; style?: CSSProperties }) {
  const sm = size === "sm";
  const inner = (
    <>
      <PhoneIcon size={sm ? 18 : 24} />
      <span className="flex flex-col leading-[1.05]">
        <span className={cx("font-semibold", sm ? "text-[9px]" : "text-[11px]")}>{APP_STORE_URL ? "Download on the" : "Coming soon to the"}</span>
        <span className={cx("font-semibold tracking-[-.3px]", sm ? "text-base" : "text-[22px]")}>App Store</span>
      </span>
    </>
  );
  const cls = cx(
    "inline-flex shrink-0 items-center gap-2 bg-ink text-on-primary no-underline ring-1 ring-line-strong ring-inset",
    sm ? "h-10 rounded-lg px-3.5" : "h-[54px] rounded-[10px] px-[18px]",
    APP_STORE_URL && "transition duration-200 hover:-translate-y-0.5 hover:text-on-primary",
    className
  );
  return APP_STORE_URL ? (
    <a href={APP_STORE_URL} className={cls} style={style} aria-label="Download on the App Store">
      {inner}
    </a>
  ) : (
    <span className={cx(cls, "opacity-90")} style={style}>
      {inner}
    </span>
  );
}

// Inline stroke icon at the design's 24px grid
export function Icon({ d, size = 18, stroke = 2, className }: { d: string; size?: number; stroke?: number; className?: string }) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={stroke} strokeLinecap="round" strokeLinejoin="round" aria-hidden className={className}>
      <path d={d} />
    </svg>
  );
}

// Paths used in more than one place
export const ICON = {
  check: "M5 12l5 5 9-10",
  bell: "M6 16V11a6 6 0 1 1 12 0v5l1.5 2h-15zM10 20h4",
  help: "M12 17v.5M9.5 9a2.5 2.5 0 1 1 3.5 2.3c-.6.3-1 .9-1 1.6V14",
  lock: "M7 11V8a5 5 0 0 1 10 0v3M6 11h12v9H6z",
  laptop: "M5 5h14v10H5zM2 19h20",
  clock: "M12 6v6l4 2M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18z",
  plus: "M12 5v14M5 12h14",
};

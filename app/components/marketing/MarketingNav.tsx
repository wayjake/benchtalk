import { useEffect, useState } from "react";
import { cx } from "~/components/ui";
import { AppMark } from "~/components/AppMark";

// The marketing pages' top bar. It floats over the page (fixed), clear at the top so the hero's
// shapes show through, and frosted once the page scrolls. Pages pad their first section by
// NAV_HEIGHT (plus the safe area) so nothing starts under it.
export const NAV_HEIGHT = 76;

const LINKS = [
  { href: "/#week", label: "How it works" },
  { href: "/#who", label: "Who it’s for" },
  { href: "/clubs", label: "For leagues" },
  { href: "/#pricing", label: "Pricing" },
  { href: "/#devices", label: "Get the app" },
];

export function MarketingNav({ signedIn }: { signedIn: boolean }) {
  const scrolled = useScrolled(8);
  return (
    <header
      className={cx(
        "fixed inset-x-0 top-0 z-50 pt-[var(--safe-top)] transition-[background-color,box-shadow,backdrop-filter] duration-300",
        scrolled ? "bg-canvas/85 shadow-[0_1px_0_var(--color-line)] backdrop-blur-md" : "bg-transparent"
      )}
    >
      <nav aria-label="Main" className="mx-auto box-border flex max-w-[1240px] items-center justify-between gap-4 px-6" style={{ height: NAV_HEIGHT }}>
        <a href="/" aria-label="BenchTalk home" className="mk-rise rounded-lg no-underline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary">
          <AppMark className="[&>span:last-child]:text-2xl" />
        </a>
        <div className="flex items-center gap-0.5 max-[900px]:hidden">
          {LINKS.map((link, i) => (
            <a key={link.href} href={link.href} className={cx(navLink, "mk-rise")} style={{ "--d": `${80 + i * 50}ms` } as React.CSSProperties}>
              {link.label}
            </a>
          ))}
        </div>
        <div className="mk-rise flex items-center gap-1.5" style={{ "--d": "350ms" } as React.CSSProperties}>
          {signedIn ? (
            <a href="/dashboard" className={startButton}>
              Go to your team
            </a>
          ) : (
            <>
              <a href="/user/login" className={navLink}>
                Sign in
              </a>
              <a href="/start" className={startButton}>
                Start free
              </a>
            </>
          )}
        </div>
      </nav>
    </header>
  );
}

const navLink =
  "inline-flex min-h-11 items-center rounded-lg px-3 text-[15px] font-semibold whitespace-nowrap text-ink no-underline transition-colors hover:bg-ink/6 hover:text-ink focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary";
const startButton =
  "inline-flex h-10 items-center rounded-lg bg-primary px-4 text-[15px] font-semibold whitespace-nowrap text-on-primary no-underline transition duration-200 hover:-translate-y-px hover:bg-primary-hover hover:text-on-primary active:scale-[0.97] pointer-coarse:h-11 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary";

function useScrolled(threshold: number) {
  const [scrolled, setScrolled] = useState(false);
  useEffect(() => {
    const update = () => setScrolled(window.scrollY > threshold);
    update();
    window.addEventListener("scroll", update, { passive: true });
    return () => window.removeEventListener("scroll", update);
  }, [threshold]);
  return scrolled;
}

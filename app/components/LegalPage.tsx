import type { ReactNode } from "react";
import { AppMark } from "~/components/AppMark";
import { cx } from "~/components/ui";
import { LEGAL, legalDate } from "~/utils/legal";

// The frame of the legal pages (/privacy, /terms, /support, /child-safety):
// public, no sign-in, readable on a phone since the apps open them from
// their menus. Their words are in each route; the company's details in
// utils/legal.ts.

const container = "mx-auto w-full max-w-3xl px-safe";

const PAGES = [
  { href: "/privacy", label: "Privacy" },
  { href: "/terms", label: "Terms" },
  { href: "/support", label: "Support" },
  { href: "/child-safety", label: "Child safety" },
];

export function LegalPage({ title, intro, updated = true, children }: { title: string; intro?: ReactNode; updated?: boolean; children: ReactNode }) {
  return (
    <div className="min-h-dvh bg-canvas text-ink">
      <header className="sticky top-0 z-50 border-b border-line bg-surface/90 pt-[var(--safe-top)] backdrop-blur">
        <nav className="mx-auto flex h-14 w-full max-w-7xl items-center justify-between gap-4 px-safe">
          <a href="/" aria-label="BenchTalk home">
            <AppMark />
          </a>
        </nav>
      </header>

      <main className={cx(container, "py-10 sm:py-14")}>
        <h1 className="font-display text-3xl font-bold tracking-tight sm:text-4xl">{title}</h1>
        {updated && <p className="mt-2 text-sm text-muted">Last updated {legalDate(LEGAL.updated)}</p>}
        {intro && <div className="mt-5 text-lg leading-relaxed">{intro}</div>}
        <div className="mt-8 space-y-8 text-[15px] leading-relaxed">{children}</div>
      </main>

      <footer className="border-t border-line bg-surface py-8">
        <div className={cx(container, "flex flex-col gap-4 text-sm text-muted sm:flex-row sm:items-center sm:justify-between")}>
          <AppMark />
          <ul className="flex flex-wrap gap-x-5 gap-y-2">
            {PAGES.map((page) => (
              <li key={page.href}>
                <a className="transition hover:text-ink" href={page.href}>{page.label}</a>
              </li>
            ))}
          </ul>
        </div>
      </footer>
    </div>
  );
}

export function LegalSection({ title, children }: { title: string; children: ReactNode }) {
  return (
    <section className="space-y-3">
      <h2 className="font-display text-xl font-bold tracking-tight">{title}</h2>
      {children}
    </section>
  );
}

export function LegalList({ children }: { children: ReactNode }) {
  return <ul className="list-disc space-y-2 pl-5 marker:text-subtle">{children}</ul>;
}

/** A link in the text: an email address, or one of BenchTalk's pages */
export function LegalLink({ href, children }: { href: string; children?: ReactNode }) {
  return (
    <a className="font-medium text-primary underline underline-offset-2 hover:text-primary-hover" href={href}>
      {children ?? href.replace(/^mailto:/, "")}
    </a>
  );
}

export function Mail() {
  return <LegalLink href={`mailto:${LEGAL.email}`} />;
}

import { AppMark } from "~/components/AppMark";
import { AppStoreBadge, Container } from "./primitives";
import { Reveal } from "./Reveal";

const COLUMNS = [
  {
    title: "Product",
    links: [
      { href: "/#week", label: "How it works" },
      { href: "/#devices", label: "Get the app" },
      { href: "/#pricing", label: "Pricing" },
      { href: "/changelog", label: "What’s new" },
    ],
  },
  {
    title: "Who it’s for",
    links: [
      { href: "/start", label: "Coaches" },
      { href: "/start", label: "Families" },
      { href: "/start", label: "Adult teams" },
      { href: "/clubs", label: "Leagues and clubs" },
    ],
  },
  {
    title: "Help",
    links: [
      { href: "/support", label: "Support" },
      { href: "/privacy", label: "Privacy" },
      { href: "/terms", label: "Terms" },
      { href: "/child-safety", label: "Child safety" },
    ],
  },
];

export function MarketingFooter({ signedIn }: { signedIn: boolean }) {
  return (
    <footer className="bg-surface pb-[var(--safe-bottom,0px)]">
      <Container className="flex flex-wrap gap-x-16 gap-y-10 pt-14 pb-10">
        <Reveal className="flex flex-[2_1_260px] flex-col gap-3">
          <AppMark className="[&>span:last-child]:text-2xl" />
          <p className="m-0 text-[15px] text-muted">Calm on the sideline.</p>
          <div className="mt-1 flex flex-wrap gap-2">
            <AppStoreBadge size="sm" />
            <span className="inline-flex h-10 items-center rounded-lg px-3 text-[13px] font-semibold text-muted ring-1 ring-line-strong ring-inset">
              Android coming soon
            </span>
          </div>
        </Reveal>
        {COLUMNS.map((column, i) => (
          <Reveal key={column.title} delay={80 + i * 80} className="flex-[1_1_140px]">
            <h3 className="m-0 text-sm font-semibold">{column.title}</h3>
            <ul className="mt-3 mb-0 flex list-none flex-col gap-2.5 p-0">
              {column.links.map((link) => (
                <li key={link.label}>
                  <a href={link.href} className={footerLink}>
                    {link.label}
                  </a>
                </li>
              ))}
              {column.title === "Help" ? (
                <li>
                  <a href={signedIn ? "/dashboard" : "/user/login"} className={footerLink}>
                    {signedIn ? "Your team" : "Sign in"}
                  </a>
                </li>
              ) : null}
            </ul>
          </Reveal>
        ))}
      </Container>
      <Container className="border-t border-line pt-5 pb-8 text-[13px] text-subtle">
        <p className="m-0">BenchTalk is independent and isn't affiliated with or endorsed by AYSO or any other league.</p>
        <p className="mt-1 mb-0">© {new Date().getFullYear()} BenchTalk</p>
      </Container>
    </footer>
  );
}

const footerLink =
  "text-[15px] text-muted no-underline transition-colors hover:text-ink focus-visible:rounded focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary";

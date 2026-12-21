import type { ReactNode } from "react";
import { cx } from "~/components/ui";
import { BenchTalkTile } from "~/components/AppMark";
import { APP_STORE_URL, AppStoreBadge, Band, Container, Eyebrow, Lede, SectionTitle } from "./primitives";
import { Reveal } from "./Reveal";

// "Same team. Any screen.": iPhone, any browser, and Android to come
export function Devices({ startHref }: { startHref: string }) {
  return (
    <Band tone="canvas" id="devices">
      <Container>
        <div className="flex flex-wrap items-end justify-between gap-6">
          <Reveal className="max-w-[720px]">
            <Eyebrow>Get the app</Eyebrow>
            <SectionTitle>Same team. Any screen.</SectionTitle>
            <div className="max-w-[620px]">
              <Lede>
                {APP_STORE_URL ? "BenchTalk is on the App Store." : "BenchTalk is coming to the App Store."} Every phone and computer can also use it in
                the browser, with nothing to install.
              </Lede>
            </div>
          </Reveal>
          {APP_STORE_URL ? <QrCard /> : null}
        </div>
        <div className="mt-10 grid grid-cols-[repeat(auto-fit,minmax(280px,1fr))] gap-4">
          <DeviceCard
            index={0}
            featured
            name="iPhone"
            body={`For coaches on the sideline and families on the go. ${APP_STORE_URL ? "Available now." : "Coming soon."}`}
            picture={<IPhone />}
            action={<AppStoreBadge />}
          />
          <DeviceCard
            index={1}
            name="Any browser"
            body="Plan the season on a big screen. Works on Mac, Windows and Chromebook."
            picture={<Laptop />}
            action={
              <a
                href={startHref}
                className="inline-flex h-12 items-center rounded-lg bg-surface px-[18px] text-base font-semibold text-primary no-underline shadow-[inset_0_0_0_1px_var(--color-line-strong)] transition duration-200 hover:-translate-y-0.5 hover:text-primary-hover focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary"
              >
                Open BenchTalk
              </a>
            }
          />
          <DeviceCard
            index={2}
            name="Android"
            body="Coming soon. Until then, Chrome works and adds BenchTalk to the Home Screen."
            picture={
              <div className="box-border flex h-[168px] w-[84px] items-center justify-center rounded-2xl border-[2.5px] border-dashed border-field text-xs font-semibold text-muted">
                Soon
              </div>
            }
            action={<span className="inline-flex h-8 items-center rounded-lg bg-surface-2 px-3 text-[13px] font-semibold text-muted">Coming soon</span>}
          />
        </div>
      </Container>
    </Band>
  );
}

// Scan to open the App Store page. Shown only once the app is live (APP_STORE_URL); hidden on
// narrow pages (mk-qr), where the phone is the one reading this.
function QrCard() {
  return (
    <Reveal kind="fade" delay={200} className="mk-qr flex items-center gap-3.5 rounded-2xl bg-surface p-3.5 shadow-[0_0_0_1px_rgb(223_228_234/0.7)]">
      {/* TODO: the QR code image for APP_STORE_URL */}
      <div className="flex size-24 items-center justify-center rounded-lg bg-surface-2 text-center text-[11px] text-muted">QR code</div>
      <span className="max-w-[120px] text-sm font-semibold">Scan with your iPhone camera</span>
    </Reveal>
  );
}

function DeviceCard({
  index,
  name,
  body,
  picture,
  action,
  featured = false,
}: {
  index: number;
  name: string;
  body: string;
  picture: ReactNode;
  action: ReactNode;
  featured?: boolean;
}) {
  return (
    <Reveal
      delay={index * 110}
      className={cx(
        "flex flex-col gap-2.5 rounded-[20px] bg-surface p-7",
        featured ? "shadow-[0_0_0_2px_var(--color-primary)]" : "shadow-[0_0_0_1px_rgb(223_228_234/0.7)]"
      )}
    >
      <div aria-hidden className="flex h-[170px] items-end justify-center">
        {picture}
      </div>
      <h3 className="mt-2.5 mb-0 font-display text-[32px] leading-none font-bold">{name}</h3>
      <p className="m-0 text-base leading-normal text-muted">{body}</p>
      <div className="mt-auto pt-2.5">{action}</div>
    </Reveal>
  );
}

function IPhone() {
  return (
    <div className="box-border h-[168px] w-[84px] rounded-[20px] bg-ink p-[5px]">
      <div className="flex size-full items-center justify-center rounded-[15px] bg-linear-160 from-primary to-game">
        {/* The logo tile turned around: primary bench on white */}
        <BenchTalkTile size={34} className="[&_path]:fill-primary [&_rect]:fill-surface" />
      </div>
    </div>
  );
}

function Laptop() {
  return (
    <div className="flex flex-col items-center">
      <div className="box-border h-[140px] w-[230px] rounded-t-[10px] bg-ink p-1.5">
        <div className="box-border flex size-full flex-col gap-[5px] rounded bg-canvas p-2">
          <span className="h-2.5 w-[40%] rounded-[3px] bg-ink" />
          {["game", "practice", "practice", "game"].map((kind, i) => (
            <span
              key={i}
              className={cx(
                "h-[18px] rounded bg-surface",
                kind === "game" ? "shadow-[inset_3px_0_0_var(--color-game)]" : "shadow-[inset_3px_0_0_var(--color-practice)]"
              )}
            />
          ))}
        </div>
      </div>
      <div className="h-3 w-[280px] rounded-b-[10px] bg-line-strong" />
    </div>
  );
}

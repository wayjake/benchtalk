import type { Route } from "./+types/home";
import { useMarketing } from "~/components/marketing/useMarketing";
import { Hero } from "~/components/marketing/Hero";
import { Ticker } from "~/components/marketing/Ticker";
import { HowItWorks } from "~/components/marketing/HowItWorks";
import { GroupTextSection } from "~/components/marketing/GroupTextSection";
import { EverythingElse } from "~/components/marketing/EverythingElse";
import { Devices } from "~/components/marketing/Devices";
import { WhoItsFor } from "~/components/marketing/WhoItsFor";
import { Pricing } from "~/components/marketing/Pricing";
import { Faq } from "~/components/marketing/Faq";
import { FinalCta } from "~/components/marketing/FinalCta";

// The landing page. The nav and footer come from the marketing layout (routes/marketing.tsx);
// each section is its own component in components/marketing/.
export function meta({}: Route.MetaArgs) {
  return [
    { title: "BenchTalk - Coaching is the fun part" },
    {
      name: "description",
      content:
        "Schedule, RSVPs, family messages and team fees in one place. Plan it on your laptop, run it from your phone. Free for every team, with Pro when you want more.",
    },
  ];
}

export default function Home() {
  const { signedIn, startHref } = useMarketing();
  return (
    <>
      <Hero startHref={startHref} signedIn={signedIn} />
      <Ticker />
      <HowItWorks />
      <GroupTextSection />
      <EverythingElse />
      <Devices startHref={startHref} />
      <WhoItsFor />
      <Pricing startHref={startHref} signedIn={signedIn} />
      <Faq />
      <FinalCta startHref={startHref} signedIn={signedIn} />
    </>
  );
}

import { Band, Container, Eyebrow, Lede, SectionTitle } from "./primitives";
import { Reveal } from "./Reveal";
import { FeatureTabs, type FeatureTab } from "./FeatureTabs";
import { MessagesPanel } from "./panels/MessagesPanel";
import { SchedulePanel } from "./panels/SchedulePanel";
import { JobsPanel } from "./panels/JobsPanel";
import { FinancesPanel } from "./panels/FinancesPanel";
import { SpeedPanel } from "./panels/SpeedPanel";

const TABS: FeatureTab[] = [
  { id: "messages", name: "Messages", label: "Channels and threads", panel: <MessagesPanel /> },
  { id: "scheduling", name: "Scheduling", label: "Even what’s not set yet", panel: <SchedulePanel /> },
  { id: "jobs", name: "Game-day jobs", label: "Who brings what", panel: <JobsPanel /> },
  { id: "finances", name: "Finances", label: "Every dollar, both ways", panel: <FinancesPanel /> },
  { id: "speed", name: "Speed", label: "Join fast, load fast", panel: <SpeedPanel /> },
];

// "Five things BenchTalk fixes": the heading, then the tab rotor
export function HowItWorks() {
  return (
    <Band id="week" tone="surface" className="scroll-mt-20">
      <Container>
        <Reveal>
          <Eyebrow>Five things BenchTalk fixes</Eyebrow>
        </Reveal>
        <Reveal delay={80}>
          <SectionTitle>From planning what’s coming to running game day.</SectionTitle>
        </Reveal>
        <Reveal delay={160}>
          <Lede>Plan from a big screen when you have a minute. Run the team from your phone when you don't.</Lede>
        </Reveal>
        <Reveal delay={240}>
          <FeatureTabs tabs={TABS} label="What BenchTalk fixes" />
        </Reveal>
      </Container>
    </Band>
  );
}

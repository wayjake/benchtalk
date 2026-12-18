import type { Route } from "./+types/terms";
import { LegalLink, LegalList, LegalPage, LegalSection, Mail } from "~/components/LegalPage";
import { LEGAL } from "~/utils/legal";

// The terms of use. People agree to them before posting (account.terms;
// users.termsAccepted holds the TERMS_VERSION they agreed to). When these
// change in substance, bump TERMS_VERSION in utils/moderation.ts and the
// apps ask everyone again.

export function meta({}: Route.MetaArgs) {
  return [
    { title: "Terms of use - BenchTalk" },
    { name: "description", content: "The rules for using BenchTalk: who can use it, what can't be posted, and payments." },
  ];
}

export default function Terms() {
  return (
    <LegalPage
      title="Terms of use"
      intro={<p>Agreeing to these is required before you post in chat or the feed (the apps ask first).</p>}
    >
      <LegalSection title="1. Who can use BenchTalk">
        <p>
          You must be 18 or older, or a team&rsquo;s coach or staff member, or a player on an adult team. You&rsquo;re responsible
          for your account and for keeping your password private.
        </p>
      </LegalSection>

      <LegalSection title="2. Your team's content">
        <p>
          You keep ownership of what you post. You let BenchTalk store and show it to the people it&rsquo;s shared with, only to
          run the service.
        </p>
      </LegalSection>

      <LegalSection title="3. No tolerance for objectionable content or abusive users">
        <p>Don&rsquo;t post or send:</p>
        <LegalList>
          <li>harassment, bullying, threats or hate;</li>
          <li>sexual content, or violence;</li>
          <li>anything that endangers a child;</li>
          <li>spam, scams or anything illegal;</li>
          <li>other people&rsquo;s private information without their consent.</li>
        </LegalList>
        <p>
          Photos and videos of children must be ones their parents would expect to be shared with the team. BenchTalk filters
          some words, and anyone can report content or block a person. Team staff and BenchTalk review reports, remove content
          that breaks these rules, and may remove people from a team or close accounts that do, within 24 hours of a report.
        </p>
      </LegalSection>

      <LegalSection title="4. Payments">
        <p>
          BenchTalk records what families owe for team costs and links to the team&rsquo;s Venmo or Zelle. Payments happen in
          those services, between you and your team; BenchTalk isn&rsquo;t a party to them and can&rsquo;t refund them.
        </p>
      </LegalSection>

      <LegalSection title="5. The service">
        <p>
          We work to keep BenchTalk running but can&rsquo;t promise it will always be available or error free. To the extent the
          law allows, BenchTalk is provided as is, and our liability is limited to $100 or the amount you paid
          us in the 12 months before the claim, whichever is greater.
        </p>
      </LegalSection>

      <LegalSection title="6. Ending">
        <p>
          You can delete your account at any time (Settings, then Delete account, or{" "}
          <LegalLink href="/delete-account">benchtalk.app/delete-account</LegalLink>). We may suspend accounts that break these
          terms.
        </p>
      </LegalSection>

      <LegalSection title="7. Changes">
        <p>If these terms change in a significant way, the apps will ask you to agree again before you post.</p>
      </LegalSection>

      <LegalSection title="8. Law">
        <p>
          These terms are governed by the laws of the State of {LEGAL.governingLaw}, USA. Contact: {LEGAL.company},{" "}
          {LEGAL.address}, <Mail />.
        </p>
      </LegalSection>
    </LegalPage>
  );
}

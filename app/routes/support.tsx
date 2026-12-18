import type { Route } from "./+types/support";
import { LegalLink, LegalList, LegalPage, LegalSection, Mail } from "~/components/LegalPage";
import { LEGAL } from "~/utils/legal";

// Support: how to reach BenchTalk, report something unsafe, and the common
// questions. Both stores want a support link (the apps' menus, /api/v1/config).

export function meta({}: Route.MetaArgs) {
  return [
    { title: "Support - BenchTalk" },
    { name: "description", content: "Get help with BenchTalk: contact us, report something unsafe, sign-in and account questions." },
  ];
}

export default function Support() {
  return (
    <LegalPage
      title="Support"
      updated={false}
      intro={<p>Questions, a problem with your account, or something you want removed: we&rsquo;re here to help.</p>}
    >
      <LegalSection title="Contact us">
        <LegalList>
          <li><strong>Email:</strong> <Mail />. We answer within one business day.</li>
          <li><strong>Mail:</strong> {LEGAL.company}, {LEGAL.address}.</li>
        </LegalList>
      </LegalSection>

      <LegalSection title="Report something unsafe">
        <p>
          In the app, press and hold a message, or open a post&rsquo;s menu, and choose Report. For anything involving a
          child&rsquo;s safety, also email <Mail /> with &ldquo;Urgent: child safety&rdquo; in the subject. If a child is in
          immediate danger, call 911.
        </p>
      </LegalSection>

      <LegalSection title="Common questions">
        <dl className="space-y-4">
          <div>
            <dt className="font-semibold">I can&rsquo;t sign in.</dt>
            <dd className="mt-1">
              Families can sign in with a 6-digit code sent by email. Coaches can reset their password from the sign-in screen. Ten
              wrong passwords lock password sign-in for 15 minutes; a code or a reset still works.
            </dd>
          </div>
          <div>
            <dt className="font-semibold">Delete my account.</dt>
            <dd className="mt-1">
              In the app, open Settings and choose Delete account, or go to{" "}
              <LegalLink href="/delete-account">benchtalk.app/delete-account</LegalLink>.
            </dd>
          </div>
          <div>
            <dt className="font-semibold">Remove my child&rsquo;s photo or details.</dt>
            <dd className="mt-1">Ask your coach, who can change or remove them, or email us.</dd>
          </div>
          <div>
            <dt className="font-semibold">Privacy.</dt>
            <dd className="mt-1">
              See the <LegalLink href="/privacy">privacy policy</LegalLink>.
            </dd>
          </div>
        </dl>
      </LegalSection>
    </LegalPage>
  );
}

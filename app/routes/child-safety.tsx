import type { Route } from "./+types/child-safety";
import { LegalList, LegalPage, LegalSection, Mail } from "~/components/LegalPage";

// Child safety standards: Google Play requires a published page for apps in
// its social and dating categories, and Apple reviews the same practices.

export function meta({}: Route.MetaArgs) {
  return [
    { title: "Child safety standards - BenchTalk" },
    { name: "description", content: "How BenchTalk prevents, handles and reports child sexual abuse and exploitation." },
  ];
}

export default function ChildSafety() {
  return (
    <LegalPage
      title="Child safety standards"
      intro={
        <p>
          BenchTalk is used by youth sports teams, so children&rsquo;s names and photos are on it even though children don&rsquo;t
          have accounts. We prohibit child sexual abuse and exploitation (CSAE) of any kind, including child sexual abuse material
          (CSAM), grooming, and sexualized images or messages involving minors.
        </p>
      }
    >
      <LegalSection title="How we keep children safe">
        <LegalList>
          <li><strong>Prevention:</strong> only a team&rsquo;s staff and the families of its players can see its feed and chat. A filter blocks sexually explicit words. Children don&rsquo;t have accounts.</li>
          <li><strong>Reporting:</strong> anyone can report a message, post, comment or person in the app, choosing &ldquo;A child may be at risk&rdquo;. Those reports go to BenchTalk, marked urgent, as well as to the team&rsquo;s staff.</li>
          <li><strong>Action:</strong> we remove CSAE content as soon as we know of it, close the accounts involved, preserve what the law requires, and report CSAM to the National Center for Missing &amp; Exploited Children (NCMEC) and to law enforcement as required by law.</li>
          <li><strong>Child safety contact:</strong> <Mail />, with &ldquo;Child safety&rdquo; in the subject. Our child safety contact can speak to our practices and compliance.</li>
        </LegalList>
      </LegalSection>
    </LegalPage>
  );
}

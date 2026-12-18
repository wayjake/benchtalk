import type { Route } from "./+types/privacy";
import { LegalLink, LegalList, LegalPage, LegalSection, Mail } from "~/components/LegalPage";
import { LEGAL } from "~/utils/legal";

// The privacy policy, written from what the code collects and sends. When a
// feature changes that (a new provider, analytics, location), change this page
// in the same pull request. The apps link it from their menus (/api/v1/config).

export function meta({}: Route.MetaArgs) {
  return [
    { title: "Privacy policy - BenchTalk" },
    { name: "description", content: "What BenchTalk collects, why, who can see it, and how to delete it." },
  ];
}

export default function Privacy() {
  return (
    <LegalPage
      title="Privacy policy"
      intro={
        <p>
          {LEGAL.company} (&ldquo;BenchTalk&rdquo;, &ldquo;we&rdquo;) runs BenchTalk, a website and apps for iPhone and Android that youth
          and adult sports teams use to plan games, message families and keep track of team costs.
        </p>
      }
    >
      <LegalSection title="Who uses BenchTalk">
        <p>
          Coaches, team staff and parents or guardians use BenchTalk, and adult players on adult teams. Children don&rsquo;t have
          accounts: a coach or parent enters a child&rsquo;s name, jersey number and photo so the team can plan lineups and
          schedules. BenchTalk isn&rsquo;t directed at children under 13, and we don&rsquo;t knowingly let them sign up.
        </p>
      </LegalSection>

      <LegalSection title="What we collect">
        <LegalList>
          <li><strong>Your account:</strong> your name, email address, password (stored only as a one-way hash), and which teams you coach or have kids on.</li>
          <li><strong>What you and your team enter:</strong> players&rsquo; names, jersey numbers, preferred positions and photos; parents&rsquo; and emergency contacts&rsquo; names, emails and phone numbers; games, practices, lineups, RSVPs, jobs and tasks.</li>
          <li><strong>What you share:</strong> messages, group chats, announcements and email replies to them; photos, videos, captions, comments, likes and reactions in your team&rsquo;s feed.</li>
          <li><strong>Team money records:</strong> what each family was billed for team costs and what they paid. When a team forwards Venmo or Zelle payment emails to BenchTalk, we read the payer&rsquo;s name, the amount, the date and the note to match the payment to a family. We never see or store bank or card details: payments happen in Venmo or your bank, outside BenchTalk.</li>
          <li><strong>Your devices:</strong> push notification addresses for each phone or browser you turn notifications on for, and for the apps, which app version you use and a sign-in token per device.</li>
          <li><strong>Reports and blocks:</strong> reports you make about content, and the people you block.</li>
          <li><strong>Logs:</strong> technical logs of requests and errors (IP address, time, the page, the app version), kept to keep the service running and secure.</li>
        </LegalList>
        <p>
          We don&rsquo;t use advertising, ad trackers or third-party analytics, we don&rsquo;t sell personal information, and we
          don&rsquo;t track you across other companies&rsquo; apps or websites.
        </p>
      </LegalSection>

      <LegalSection title="How we use it">
        <p>
          To run BenchTalk for your team: show your schedule and messages, send notifications and emails you or your team asked
          for, keep the team&rsquo;s books, match payments, keep accounts secure (for example, limiting wrong passwords), handle
          reports, and fix problems. When a coach asks BenchTalk&rsquo;s assistant to suggest a lineup or import a roster, the
          players&rsquo; names and positions (or the roster file) are sent to an AI provider to do that, and to nothing else.
        </p>
      </LegalSection>

      <LegalSection title="Who can see what">
        <LegalList>
          <li><strong>Your team:</strong> staff and families on a team see the team&rsquo;s schedule, chat, channels they&rsquo;re in and feed. Private messages are seen only by the people in them. A team&rsquo;s staff see the roster and contact details, and money records for the whole team; each family sees only its own.</li>
          <li>
            <strong>Service providers</strong> that store or process data for us, under contracts that require them to protect it and use it only for us:
            <ul className="mt-2 list-[circle] space-y-1 pl-5">
              <li>Vercel (hosting)</li>
              <li>Turso (database)</li>
              <li>UploadThing (photo and video storage)</li>
              <li>Resend (email)</li>
              <li>Ably (live chat updates)</li>
              <li>Apple, Google and Mozilla push services (notifications)</li>
              <li>OpenAI and OpenRouter (the AI assistant; only when a coach uses it)</li>
            </ul>
          </li>
          <li><strong>The law:</strong> if required by law, or to protect someone&rsquo;s safety.</li>
        </LegalList>
        <p>
          Photos and videos in the feed are stored at unguessable web addresses. BenchTalk only shows them to people on the team,
          but anyone who is given a file&rsquo;s direct address can open it.
        </p>
      </LegalSection>

      <LegalSection title="How long we keep it">
        <p>
          We keep your account until you delete it. Teams&rsquo; records stay with the team while it exists. Feed drafts you
          don&rsquo;t post are deleted after a day. Logs are kept for up to 30 days.
        </p>
      </LegalSection>

      <LegalSection title="Deleting your account">
        <p>
          Delete your account in the app (Settings, then Delete account) or on the web at{" "}
          <LegalLink href="/delete-account">benchtalk.app/delete-account</LegalLink>. It happens right away and removes:
        </p>
        <LegalList>
          <li>your sign-in, devices and notifications;</li>
          <li>your links to teams and kids;</li>
          <li>your photos, videos, posts, comments, likes and reactions.</li>
        </LegalList>
        <p>
          Messages you sent stay in their conversations, shown from &ldquo;Deleted account&rdquo;, so the people you wrote to can
          still follow them. Team money records stay with the team&rsquo;s books without your name, because the team needs them
          to keep its accounts correct.
        </p>
        <p>
          A coach can remove a player, and with them that child&rsquo;s photo and details, from the team at any time. A parent can
          ask the coach to, or write to us.
        </p>
      </LegalSection>

      <LegalSection title="Your choices and rights">
        <p>
          You can change your name and notification settings, and turn off any kind of notification except important team
          updates. Depending on where you live (for example California, or the EU and UK) you have the right to access, correct,
          delete or move your personal information, and to object to some uses. Write to us at <Mail /> and we&rsquo;ll answer
          within 30 days.
        </p>
      </LegalSection>

      <LegalSection title="Children's privacy">
        <p>
          Coaches and parents, not children, enter children&rsquo;s information, for running the team. If you&rsquo;re a parent
          and want your child&rsquo;s information corrected or removed, ask your coach or write to us at <Mail />. If we learn a
          child under 13 has an account, we delete it.
        </p>
      </LegalSection>

      <LegalSection title="Security">
        <p>
          Passwords are hashed, sign-in links and codes are single-use and short-lived, connections are encrypted, and wrong
          passwords are limited. No system is perfectly secure; tell us at <Mail /> if you find a problem.
        </p>
      </LegalSection>

      <LegalSection title="Changes">
        <p>We&rsquo;ll post changes here and update the date above. For a significant change we&rsquo;ll tell you in the app or by email.</p>
      </LegalSection>

      <LegalSection title="Contact">
        <p>{LEGAL.company}, {LEGAL.address}, <Mail />.</p>
      </LegalSection>
    </LegalPage>
  );
}

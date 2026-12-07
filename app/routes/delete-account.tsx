import type { Route } from "./+types/delete-account";
import { Form, Link, data, redirect, useNavigation } from "react-router";
import { Trash } from "@phosphor-icons/react";
import { Alert, Button, Card, buttonClass, inputClass, labelClass } from "~/components/ui";
import { destroySession, getSession } from "~/sessions.server";
import { deleteAccount, ownedTeamPlan } from "~/utils/account-delete.server";
import { getUser } from "~/utils/auth.server";

// Deleting a BenchTalk account on the web. Both app stores require deletion
// inside the app (the apps call POST /api/v1/account/delete), and Google Play
// also wants a web page that does it without the app: this one, linked from
// the Play listing, /support, and Account settings on the web. Signed out, it
// says how to sign in first. What's removed and kept: utils/account-delete.server.ts.

export function meta({}: Route.MetaArgs) {
  return [
    { title: "Delete your BenchTalk account" },
    { name: "description", content: "Delete your BenchTalk account and the personal data that goes with it." },
  ];
}

const CONFIRM_WORD = "DELETE";

export async function loader({ request }: Route.LoaderArgs) {
  const url = new URL(request.url);
  if (url.searchParams.get("done") === "1") return data({ state: "done" as const });
  const user = await getUser(request, false);
  if (!user) return data({ state: "signedOut" as const });
  return data({ state: "signedIn" as const, email: user.email, teams: await ownedTeamPlan(user.id) });
}

export async function action({ request }: Route.ActionArgs) {
  const user = await getUser(request, false);
  if (!user) return redirect("/delete-account");
  const formData = await request.formData();
  if (String(formData.get("confirm") ?? "").trim().toUpperCase() !== CONFIRM_WORD) {
    return data({ error: `Type ${CONFIRM_WORD} to confirm.` }, { status: 400 });
  }
  await deleteAccount(user.id);
  const session = await getSession(request.headers.get("Cookie"));
  return redirect("/delete-account?done=1", { headers: { "Set-Cookie": await destroySession(session) } });
}

const REMOVED = [
  "Your sign-in: email, password, and every phone and browser you're signed in on",
  "Your name, notification settings and calendar link",
  "Your links to teams and kids, and your staff roles",
  "Photos, videos and posts you shared in team feeds, with your comments and likes",
  "Your reactions, and the people you blocked",
];
const KEPT = [
  "Messages you sent stay in their conversations, shown from \"Deleted account\", so the people you wrote to can still follow them",
  "Money records (what was billed and paid) stay with the team's books, without your name",
  "What your coach entered about your kids (roster, RSVPs) belongs to the team and stays with it",
];

export default function DeleteAccount({ loaderData, actionData }: Route.ComponentProps) {
  const busy = useNavigation().state === "submitting";

  if (loaderData.state === "done") {
    return (
      <>
        <h1 className="font-display text-3xl font-bold tracking-tight sm:text-4xl">Your account is deleted</h1>
        <p className="mt-2 text-muted">
          Your BenchTalk account and the personal data listed on the last page are gone, and you've been signed out
          everywhere. If you sign in again with the same email later, you'll start a new, empty account.
        </p>
        <Link to="/" className={buttonClass({ variant: "secondary", className: "mt-6" })}>
          Go to BenchTalk
        </Link>
      </>
    );
  }

  return (
    <>
      <div className="mb-6">
        <h1 className="font-display text-3xl font-bold tracking-tight sm:text-4xl">Delete your BenchTalk account</h1>
        <p className="mt-1 text-muted">
          This works for the BenchTalk website and the BenchTalk apps for iPhone and Android, which share one account.
          It happens right away and can't be undone.
        </p>
      </div>

      <Card className="mb-4 p-6 sm:p-8">
        <h2 className="text-base font-semibold">What's deleted</h2>
        <ul className="mt-2 list-disc space-y-1 pl-5 text-sm text-muted">
          {REMOVED.map((line) => <li key={line}>{line}</li>)}
        </ul>
        <h2 className="mt-5 text-base font-semibold">What stays</h2>
        <ul className="mt-2 list-disc space-y-1 pl-5 text-sm text-muted">
          {KEPT.map((line) => <li key={line}>{line}</li>)}
        </ul>
      </Card>

      {loaderData.state === "signedOut" ? (
        <Card className="p-6 sm:p-8">
          <h2 className="text-base font-semibold">Sign in first</h2>
          <p className="mt-1 text-sm text-muted">
            So nobody else can delete your account, sign in, then come back to this page. Families can get a 6-digit code
            by email instead of a password; after signing in that way, open Settings and choose Delete account.
          </p>
          <div className="mt-4 flex flex-col gap-2 sm:flex-row">
            <Link to="/user/login?redirectTo=/delete-account" className={buttonClass({ className: "w-full sm:w-auto" })}>
              Sign in with a password
            </Link>
            <Link to="/user/magic-link" className={buttonClass({ variant: "secondary", className: "w-full sm:w-auto" })}>
              Email me a code
            </Link>
          </div>
        </Card>
      ) : (
        <Card className="p-6 sm:p-8">
          <p className="text-sm text-muted">
            Signed in as <span className="font-medium text-ink">{loaderData.email}</span>.
          </p>
          {loaderData.teams.length > 0 && (
            <div className="mt-4">
              <h2 className="text-base font-semibold">Teams you own</h2>
              <ul className="mt-2 space-y-1 text-sm text-muted">
                {loaderData.teams.map((t) => (
                  <li key={t.teamId}>
                    <span className="font-medium text-ink">{t.name}</span>:{" "}
                    {t.nextOwner
                      ? `${t.nextOwner} becomes the owner.`
                      : t.archived
                        ? "already archived; it stays that way."
                        : "it's archived, since nobody else is on its staff. Families can still see its history."}
                  </li>
                ))}
              </ul>
            </div>
          )}
          <Form method="post" className="mt-5 space-y-4">
            {actionData?.error && <Alert>{actionData.error}</Alert>}
            <div>
              <label htmlFor="confirm" className={labelClass}>
                Type {CONFIRM_WORD} to confirm
              </label>
              <input id="confirm" name="confirm" autoComplete="off" autoCapitalize="characters" required className={inputClass} />
            </div>
            <Button type="submit" variant="danger" size="lg" className="w-full sm:w-auto" disabled={busy}>
              <Trash size={18} /> {busy ? "Deleting…" : "Delete my account"}
            </Button>
          </Form>
        </Card>
      )}
    </>
  );
}

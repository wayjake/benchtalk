import { useTeamWords } from "~/hooks/useTeamWords";
import type { Route } from "./+types/team.settings";
import { Form, Link, data, useNavigation } from "react-router";
import { useState, type ReactNode } from "react";
import { getUser } from "~/utils/auth.server";
import { requireTeamAccess, teamIdFromCode } from "~/utils/team-access.server";
import { SettingsError, teamSettings, teamSettingsAction } from "~/utils/team-settings.server";
import { CopyButton, RoleSelect, StaffInviteForm } from "~/components/StaffInviteForm";
import { Alert, Badge, Button, Card, CardHeader, Page, PageHeader, PlayerAvatar, buttonClass, hintClass, inputClass, labelClass } from "~/components/ui";
import { APP_TIME_ZONE } from "~/utils/dates";
import { StaffBadge } from "~/components/StaffBadge";
import { Archive, ArrowCounterClockwise, Crown, EnvelopeSimple, UserCircle } from "@phosphor-icons/react";
import { ARRIVE_CHOICES, arriveLabel } from "~/utils/arrival";
import { TEAM_KIND_CHOICES, ageGroupLabel, type TeamKind } from "~/utils/team-words";
import { TeamKindPicker } from "~/components/TeamFields";

export async function loader({ request, params }: Route.LoaderArgs) {
  const user = await getUser(request);
  const teamId = await teamIdFromCode(params.teamCode);
  const access = await requireTeamAccess(teamId, user.id);
  const { team, role, staff, pendingInvites, playerCount, emailConfigured } = await teamSettings(access, request);
  return data({ team, role, me: { id: user.id }, staff, pendingInvites, playerCount, emailConfigured });
}

export async function action({ request, params }: Route.ActionArgs) {
  const user = await getUser(request);
  const teamId = await teamIdFromCode(params.teamCode);
  const access = await requireTeamAccess(teamId, user.id);
  const formData = await request.formData();
  const raw = String(formData.get("_action") ?? "");
  // Archive and Unarchive answer in the same card
  const intent = raw === "unarchive" ? "archive" : raw;
  try {
    const done = await teamSettingsAction(access, user, raw, formData, request);
    return data({ intent, ...done });
  } catch (e) {
    if (e instanceof SettingsError) return data({ intent, error: e.message }, { status: e.status });
    throw e;
  }
}

export function meta({}: Route.MetaArgs) {
  return [
    { title: "Team settings - BenchTalk" },
    { name: "description", content: "Team details and coaches" },
  ];
}


export default function TeamSettings({ loaderData, actionData }: Route.ComponentProps) {
  const w = useTeamWords();
  const { team, role, me, staff, pendingInvites, playerCount, emailConfigured } = loaderData;
  const adult = team.kind === "adult";
  const navigation = useNavigation();
  const busy = (intent: string) =>
    navigation.state === "submitting" && navigation.formData?.get("_action") === intent;

  const message = (intent: string) => {
    if (!actionData || actionData.intent !== intent) return null;
    if ("error" in actionData && actionData.error) {
      return <Alert className="mt-4">{actionData.error}</Alert>;
    }
    if ("success" in actionData && actionData.success) {
      return <Alert tone="success" className="mt-4">{actionData.success}</Alert>;
    }
    return null;
  };

  const inviteResult = actionData && "invite" in actionData ? actionData.invite : null;

  return (
    <Page width="narrow" className="space-y-6">
      <PageHeader title="Settings" description="Team details and who's on the team staff." />

      {/* Team details */}
      <Card className="p-5 sm:p-6">
        <CardHeader title="Team details" />
        <p className="mt-0.5 text-sm text-muted">These fill in the top of your game cards.</p>
        <Form method="post" className="mt-5 space-y-4">
          <input type="hidden" name="_action" value="updateTeam" />
          <div>
            <label htmlFor="name" className={labelClass}>Team name</label>
            <input id="name" name="name" required defaultValue={team.name} className={inputClass} />
          </div>
          {adult ? (
            <div>
              <label htmlFor="ageGroup" className={labelClass}>{ageGroupLabel(team.kind)}</label>
              <input id="ageGroup" name="ageGroup" defaultValue={team.ageGroup ?? ""} placeholder="Over 30, Div 2" className={inputClass} />
            </div>
          ) : (
            <div className="grid grid-cols-1 gap-4 sm:grid-cols-3">
              <div>
                <label htmlFor="region" className={labelClass}>Region</label>
                <input id="region" name="region" defaultValue={team.region ?? ""} placeholder="254" className={inputClass} />
              </div>
              <div>
                <label htmlFor="ageGroup" className={labelClass}>{ageGroupLabel(team.kind)}</label>
                <input id="ageGroup" name="ageGroup" defaultValue={team.ageGroup ?? ""} placeholder="BU14" className={inputClass} />
              </div>
              <div>
                <label htmlFor="teamNumber" className={labelClass}>Team number</label>
                <input id="teamNumber" name="teamNumber" defaultValue={team.teamNumber ?? ""} placeholder="4" className={inputClass} />
              </div>
            </div>
          )}
          <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
            <div>
              <label htmlFor="season" className={labelClass}>Season</label>
              <input id="season" name="season" defaultValue={team.season ?? ""} placeholder="Fall 2026" className={inputClass} />
            </div>
            <div>
              <span className={labelClass}>Format</span>
              <div className="flex h-[42px] items-center">
                <Badge tone="primary" className="px-2 py-1 text-sm">{team.format}</Badge>
              </div>
            </div>
          </div>
          <div className="pt-1">
            <Button type="submit" disabled={busy("updateTeam")}>
              {busy("updateTeam") ? "Saving…" : "Save details"}
            </Button>
          </div>
          {message("updateTeam")}
        </Form>
      </Card>

      <TeamKindCard kind={adult ? "adult" : "youth"} owner={role === "owner"} playerCount={playerCount} busy={busy("setKind")} message={message("setKind")} />

      <ArrivalDefaults
        game={team.gameArriveMinutes}
        practice={team.practiceArriveMinutes}
        busy={busy("arriveDefaults")}
        message={message("arriveDefaults")}
      />

      {/* Personal settings moved to the Account page (avatar menu, top right) */}
      <Card className="flex items-center gap-3 p-5 sm:p-6">
        <UserCircle size={28} className="shrink-0 text-muted" aria-hidden />
        <p className="min-w-0 flex-1 text-sm text-muted">
          Your name, notifications and email address are in your account, and apply to every team.
        </p>
        <Link to="/dashboard/account" className={buttonClass({ variant: "secondary", size: "sm" })}>
          Account settings
        </Link>
      </Card>

      {/* Team staff */}
      <Card className="p-5 sm:p-6">
        <CardHeader title="Team staff" count={staff.length} />
        <p className="mt-0.5 text-sm text-muted">
          Coaches, assistant coaches, and team managers can all plan lineups, manage the roster, edit games, and message {w.families}.
          {w.Families} see each person's role next to their messages.
        </p>

        <ul className="mt-3 divide-y divide-line">
          {staff.map((member) => (
            <li key={member.userId} className="flex flex-wrap items-center gap-3 py-3">
              <div className="flex min-w-0 flex-1 items-center gap-3">
                <PlayerAvatar player={{ name: member.name || member.email }} size="md" />
                <div className="min-w-0">
                  <div className="flex flex-wrap items-center gap-1.5">
                    <span className="truncate font-medium">{member.name || member.email}</span>
                    {member.userId === me.id && <span className="font-normal text-subtle">(you)</span>}
                    {member.isOwner && (
                      <Badge className="shrink-0" title="Created the team. Only the owner can invite, remove, or change roles.">
                        <Crown size={12} weight="fill" />
                        Owner
                      </Badge>
                    )}
                  </div>
                  {member.name && <div className="truncate text-sm text-muted">{member.email}</div>}
                </div>
              </div>
              {role === "owner" ? (
                <div className="flex shrink-0 items-center gap-1">
                  <Form method="post">
                    <input type="hidden" name="_action" value="setRole" />
                    <input type="hidden" name="userId" value={member.userId} />
                    <RoleSelect
                      key={member.role}
                      name="role"
                      defaultValue={member.role}
                      aria-label={`Role for ${member.name || member.email}`}
                      onChange={(e) => e.currentTarget.form?.requestSubmit()}
                      disabled={busy("setRole")}
                    />
                  </Form>
                  {!member.isOwner && (
                    <Form method="post">
                      <input type="hidden" name="_action" value="removeMember" />
                      <input type="hidden" name="userId" value={member.userId} />
                      <Button type="submit" variant="danger-soft" size="sm">Remove</Button>
                    </Form>
                  )}
                </div>
              ) : (
                <StaffBadge role={member.role} />
              )}
            </li>
          ))}
          {pendingInvites.map((invite) => (
            <li key={invite.id} className="flex flex-wrap items-center gap-3 py-3">
              <div className="flex min-w-0 flex-1 items-center gap-3">
                <div
                  aria-hidden
                  className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl border border-dashed border-line-strong text-subtle"
                >
                  <EnvelopeSimple size={18} />
                </div>
                <div className="min-w-0">
                  <div className="flex flex-wrap items-center gap-2">
                    <span className="truncate font-medium">{invite.email}</span>
                    <Badge tone="warning" className="shrink-0">Invited</Badge>
                    <StaffBadge role={invite.role} />
                  </div>
                  <div className="text-sm text-muted">
                    Expires {formatInviteExpiry(invite.expiresAt)}
                  </div>
                </div>
              </div>
              <div className="flex shrink-0 gap-1">
                <CopyButton value={invite.url} />
                <Form method="post">
                  <input type="hidden" name="_action" value="revokeInvite" />
                  <input type="hidden" name="inviteId" value={invite.id} />
                  <Button type="submit" variant="danger-soft" size="sm">Revoke</Button>
                </Form>
              </div>
            </li>
          ))}
        </ul>
        {message("setRole")}
        {message("removeMember")}
        {message("revokeInvite")}
      </Card>

      {/* Invite to the staff (owner only) */}
      {role === "owner" && (
        <Card className="p-5 sm:p-6">
          <CardHeader title="Add to the team staff" />
          <p className="mt-0.5 text-sm text-muted">
            They'll be able to plan lineups, manage the roster, and edit games on this team. Only you can invite or
            remove staff. To give a {w.parent} who's already on the app a role, use {w.Families}. To invite someone to several
            of your teams at once, use your <Link to="/dashboard/account#teams" className="font-medium text-primary hover:underline">Account</Link>.
          </p>
          <StaffInviteForm
            teamId={team.id}
            emailConfigured={emailConfigured}
            error={actionData?.intent === "invite" && "error" in actionData ? actionData.error : null}
            invite={inviteResult}
          />
        </Card>
      )}

      <ArchiveCard archived={Boolean(team.archivedAt)} isOwner={role === "owner"} message={message("archive")} />
    </Page>
  );
}

// Pinned to the app's time zone so the server and browser render the same text
function formatInviteExpiry(iso: string) {
  return new Intl.DateTimeFormat("en-US", { month: "short", day: "numeric", timeZone: APP_TIME_ZONE }).format(new Date(iso));
}

// A past season: hide the team from the switcher and the team list, or bring it back
function ArchiveCard({ archived, isOwner, message }: { archived: boolean; isOwner: boolean; message: React.ReactNode }) {
  const [confirming, setConfirming] = useState(false);
  const navigation = useNavigation();
  const busy = navigation.formData?.get("_action") === "archive" || navigation.formData?.get("_action") === "unarchive";

  return (
    <Card className="p-5 sm:p-6">
      <CardHeader title={archived ? "This team is archived" : "Archive this team"} />
      <p className="mt-1 text-sm text-muted">
        {archived
          ? "It's hidden from the team switcher and your team list for everyone on staff. Everything is still here, and it works as before."
          : "For a season that's over: the team drops out of the team switcher and your team list for everyone on staff. Nothing is deleted, and you can still open it from All teams > Archived teams, or bring it back."}
      </p>
      {!isOwner ? (
        <p className="mt-3 text-sm text-muted">Only the team's owner can {archived ? "bring it back" : "archive it"}.</p>
      ) : archived ? (
        <Form method="post" className="mt-4">
          <input type="hidden" name="_action" value="unarchive" />
          <Button type="submit" variant="secondary" disabled={busy}>
            <ArrowCounterClockwise size={18} />
            {busy ? "Restoring…" : "Unarchive team"}
          </Button>
        </Form>
      ) : confirming ? (
        <Form method="post" className="mt-4 flex flex-wrap items-center gap-2 rounded-xl bg-surface-2 p-3" onSubmit={() => setConfirming(false)}>
          <input type="hidden" name="_action" value="archive" />
          <p className="min-w-0 flex-1 text-sm font-medium">Hide it from everyone's team list?</p>
          <Button variant="ghost" size="sm" onClick={() => setConfirming(false)}>
            Keep it
          </Button>
          <Button type="submit" size="sm" disabled={busy}>
            <Archive size={16} />
            Archive
          </Button>
        </Form>
      ) : (
        <Button variant="secondary" className="mt-4" onClick={() => setConfirming(true)}>
          <Archive size={18} />
          Archive team
        </Button>
      )}
      {message}
    </Card>
  );
}


// How early families should arrive, by default. Each game and practice can
// pick its own instead (or none), and keeps it when these change.
function ArrivalDefaults({
  game,
  practice,
  busy,
  message,
}: {
  game: number | null;
  practice: number | null;
  busy: boolean;
  message: ReactNode;
}) {
  const w = useTeamWords();
  const select = (id: string, label: string, value: number | null) => (
    <div>
      <label htmlFor={id} className={labelClass}>{label}</label>
      <select id={id} name={id} defaultValue={value ? String(value) : ""} className={inputClass}>
        <option value="">No arrival time</option>
        {[...new Set([...ARRIVE_CHOICES, ...(value ? [value] : [])])].sort((a, b) => a - b).map((n) => (
          <option key={n} value={String(n)}>{arriveLabel(n)}</option>
        ))}
      </select>
    </div>
  );
  return (
    <Card className="p-5 sm:p-6">
      <CardHeader title="Arrival times" />
      <p className="mt-0.5 text-sm text-muted">
        How early {w.families} should get there. They see "Arrive by" on their schedule, and synced calendars get an Arrive event
        before the game or practice.
      </p>
      <Form method="post" className="mt-5 space-y-4">
        <input type="hidden" name="_action" value="arriveDefaults" />
        <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
          {select("gameArriveMinutes", "Games", game)}
          {select("practiceArriveMinutes", "Practices", practice)}
        </div>
        <p className={hintClass}>
          Applies to every game or practice left on Team default, including ones already scheduled. One you gave its own arrival
          time (or none) keeps it.
        </p>
        <div className="pt-1">
          <Button type="submit" disabled={busy}>
            {busy ? "Saving…" : "Save arrival times"}
          </Button>
        </div>
        {message}
      </Form>
    </Card>
  );
}

// Youth or adult. Only the owner changes it, and only while there are no players
// yet; with players it would change who has access (roadmap Phase 3).
function TeamKindCard({
  kind,
  owner,
  playerCount,
  busy,
  message,
}: {
  kind: TeamKind;
  owner: boolean;
  playerCount: number;
  busy: boolean;
  message: ReactNode;
}) {
  const [picked, setPicked] = useState<TeamKind>(kind);
  const current = TEAM_KIND_CHOICES.find((c) => c.kind === kind)!;
  const canChange = owner && playerCount === 0;
  return (
    <Card className="p-5 sm:p-6">
      <CardHeader title="Kind of team" />
      {canChange ? (
        <Form method="post" className="mt-4 space-y-4">
          <input type="hidden" name="_action" value="setKind" />
          <TeamKindPicker value={picked} onChange={setPicked} legend="Who gets the app?" hint="You can change this until you add players." />
          <Button type="submit" disabled={busy || picked === kind}>
            {busy ? "Saving…" : "Save"}
          </Button>
          {message}
        </Form>
      ) : (
        <>
          <p className="mt-2 font-semibold text-ink">{current.label}</p>
          <p className="mt-0.5 text-sm text-muted">{current.hint}</p>
          <p className={`${hintClass} mt-3`}>
            {owner
              ? "Switching a team that has players between youth and adult is coming."
              : "Only the team owner can change this."}
          </p>
          {message}
        </>
      )}
    </Card>
  );
}

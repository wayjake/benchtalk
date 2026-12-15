import type { Route } from "./+types/team.rsvps";
import { Link, data, useSearchParams } from "react-router";
import { getUser } from "~/utils/auth.server";
import { requireTeamAccess } from "~/utils/team-access.server";
import { getTeamEvent } from "~/utils/schedule.server";
import { RSVP_LABELS, type RsvpStatus } from "~/utils/schedule";
import { formatGameDate, formatGameTime, formatTimeRange } from "~/utils/dates";
import { RsvpButtons } from "~/components/RsvpButtons";
import { Alert, Badge, Card, Page, PageHeader, PlayerAvatar, buttonClass, cx } from "~/components/ui";
import { BellRinging } from "@phosphor-icons/react";
import { navMotion } from "~/utils/nav-motion";
import { teamIdFromCode } from "~/utils/team-access.server";
import { useTeamWords } from "~/hooks/useTeamWords";
import { parseId } from "~/utils/ids";
import { teamPath } from "~/utils/team-path";
import { loadStaffEvent, staffEventAction } from "~/utils/staff-event.server";
import { StaffEventJobs } from "~/components/EventJobs";

async function load(request: Request, params: { teamCode: string; eventType: string; eventId: string }) {
  const user = await getUser(request);
  const teamId = (await teamIdFromCode(params.teamCode));
  await requireTeamAccess(teamId, user.id);
  const event = await getTeamEvent(teamId, params.eventType, parseId(params.eventId));
  if (!event) throw new Response("Event not found", { status: 404 });
  return { user, teamId, event };
}

export async function loader({ request, params }: Route.LoaderArgs) {
  const { teamId, event } = await load(request, params);
  return data(await loadStaffEvent(teamId, event));
}

export async function action({ request, params }: Route.ActionArgs) {
  const { user, teamId, event } = await load(request, params);
  const formData = await request.formData();
  const intent = formData.get("_action");
  const result = await staffEventAction(typeof intent === "string" ? intent : "", formData, user.id, teamId, event);
  return "error" in result ? data({ error: result.error }, { status: result.status }) : data(result);
}

export function meta({}: Route.MetaArgs) {
  return [{ title: "Event - BenchTalk" }];
}

const order: (RsvpStatus | null)[] = ["yes", "maybe", "no", null];
const groupTitle = (s: RsvpStatus | null) => (s ? RSVP_LABELS[s] : "No reply yet");
// Going is confirmed, maybe and can't go are settled (neutral), no reply needs the coach
const groupTone = { yes: "text-success", maybe: "text-muted", no: "text-muted" } as const;

export default function EventRsvps({ loaderData, actionData, params }: Route.ComponentProps) {
  const { event, players, today, jobs, familyOptions, staffOptions } = loaderData;
  const w = useTeamWords();
  const [searchParams] = useSearchParams();
  const reminded = searchParams.get("reminded");
  const failed = Number(searchParams.get("failed") ?? 0);
  const past = event.date < today;
  const time = event.type === "game" ? formatGameTime(event.time) : formatTimeRange(event.time, event.endTime);

  return (
    <Page width="narrow">
      <PageHeader
        back={{ to: `${teamPath(params.teamCode)}/games`, label: "Schedule" }}
        title={event.type === "game" ? event.title : "Practice"}
        description={[formatGameDate(event.date), time, event.arriveBy ? `Arrive ${formatGameTime(event.arriveBy)}` : null, event.location].filter(Boolean).join(" · ")}
      />

      {event.cancelled && <Alert tone="warning" className="mb-6">This {event.type} is cancelled.</Alert>}
      {reminded !== null && (
        <Alert tone={failed > 0 ? "warning" : "success"} className="mb-6">
          {Number(reminded) === 0 ? "Nobody was reminded." : `Messaged ${reminded} ${reminded === "1" ? w.family : w.families}.`}
          {failed > 0 && ` ${failed} ${failed === 1 ? "email" : "emails"} didn't send. Check the Messages tab.`}
        </Alert>
      )}

      <StaffEventJobs jobs={jobs} families={familyOptions} staff={staffOptions} canRemind={!past && !event.cancelled} />

      <div className="space-y-6">
        {order.map((status) => {
          const group = players.filter((p) => p.status === status);
          if (group.length === 0) return null;
          return (
            <section key={status ?? "none"}>
              <div className="mb-2 flex min-h-11 items-center justify-between gap-3">
                <h2 className={cx("text-sm font-semibold", status ? groupTone[status] : "text-warning")}>
                  {groupTitle(status)} <span className="font-normal text-subtle tabular">{group.length}</span>
                </h2>
                {!status && !past && !event.cancelled && (
                  <Link
                    to={`${teamPath(params.teamCode)}/rsvps/${event.type}/${event.id}/remind`}
                    {...navMotion("push")}
                    className={buttonClass({ variant: "secondary", size: "sm" })}
                  >
                    <BellRinging size={16} />
                    Remind
                  </Link>
                )}
              </div>
              <Card>
                <ul className="divide-y divide-line">
                  {group.map((p) => (
                    <li key={p.id} className="flex flex-col gap-3 p-3 sm:flex-row sm:items-center sm:px-4">
                      <div className="flex min-w-0 flex-1 items-center gap-3">
                        <PlayerAvatar player={p} size="sm" />
                        <div className="min-w-0">
                          <div className="truncate font-semibold">{p.name}</div>
                          <div className="truncate text-xs text-muted">
                            {p.respondedBy ? (
                              `Answered by ${p.respondedBy}`
                            ) : p.familyLinked ? (
                              w.kind === "adult" ? "On the app" : "Family is on the app"
                            ) : (
                              <Badge>{w.kind === "adult" ? "Not on the app" : "Family not on the app"}</Badge>
                            )}
                          </div>
                        </div>
                      </div>
                      {!past && !event.cancelled && (
                        <div className="sm:w-72">
                          <RsvpButtons playerId={p.id} eventType={event.type} eventId={event.id} status={p.status} label={p.name} size="sm" />
                        </div>
                      )}
                    </li>
                  ))}
                </ul>
              </Card>
            </section>
          );
        })}
      </div>
    </Page>
  );
}

import type { Route } from "./+types/team.reports";
import { Form, data, useNavigation } from "react-router";
import { Flag } from "@phosphor-icons/react";
import { Badge, Button, Card, EmptyState, Page, PageHeader } from "~/components/ui";
import { getUser } from "~/utils/auth.server";
import { formatMessageTime } from "~/utils/dates";
import { REPORT_REASON_LABELS } from "~/utils/moderation";
import { canResolveReport, handledLabel, reportSubject, reviewNote } from "~/utils/reports-json";
import { listReports, resolveReport } from "~/utils/moderation.server";
import { parseId } from "~/utils/ids";
import { requireTeamAccess, teamIdFromCode } from "~/utils/team-access.server";

// Staff only: what people on the team reported (App Review 1.2 and Google Play
// ask for "timely responses"). Remove takes the message, post or comment down
// for everyone; Dismiss closes the report. A report about anyone on the staff
// is listed but only BenchTalk acts on it (it's emailed to REPORTS_EMAIL).

export function meta() {
  return [{ title: "Reports - BenchTalk" }];
}

export async function loader({ request, params }: Route.LoaderArgs) {
  const user = await getUser(request);
  const teamId = await teamIdFromCode(params.teamCode);
  await requireTeamAccess(teamId, user.id);
  return data({ reports: await listReports(teamId, user.id) });
}

export async function action({ request, params }: Route.ActionArgs) {
  const user = await getUser(request);
  const teamId = await teamIdFromCode(params.teamCode);
  await requireTeamAccess(teamId, user.id);
  const form = await request.formData();
  const reportId = parseId(form.get("reportId"));
  const intent = form.get("_action");
  if (!reportId || (intent !== "remove" && intent !== "dismiss")) return data({ error: "Unknown action" }, { status: 400 });
  const result = await resolveReport(teamId, reportId, user.id, intent);
  if (result === "done") return data({ ok: true });
  if (result === "staff") return data({ error: "This report is about someone on the team's staff, so BenchTalk reviews it." }, { status: 403 });
  return data({ error: "That report is already closed." }, { status: 409 });
}

export default function TeamReports({ loaderData }: Route.ComponentProps) {
  const { reports } = loaderData;
  const busy = useNavigation().state === "submitting";
  const open = reports.filter((r) => r.status === "open");
  const closed = reports.filter((r) => r.status !== "open");

  return (
    <Page width="narrow">
      <PageHeader
        title="Reports"
        description="Messages, posts and people someone on the team reported. Remove what breaks the rules; it's gone for everyone."
      />
      {open.length === 0 && (
        <EmptyState icon={<Flag size={28} />} title="Nothing to look at">
          When someone reports a message, post or comment, it shows up here and staff get a notification.
        </EmptyState>
      )}
      <div className="space-y-3">
        {open.map((r) => (
          <Card key={r.id} className="p-5">
            <div className="flex flex-wrap items-center gap-2">
              <Badge tone={r.reason === "safety" ? "danger" : "warning"}>{REPORT_REASON_LABELS[r.reason]}</Badge>
              <span className="text-sm text-muted">
                {reportSubject(r)} · reported by {r.reporterName} · {formatMessageTime(r.createdAt)}
              </span>
            </div>
            {r.excerpt && <p className="mt-3 rounded-lg bg-canvas p-3 text-sm">{r.excerpt}</p>}
            {r.details && <p className="mt-2 text-sm text-muted">“{r.details}”</p>}
            {canResolveReport(r) ? (
              <Form method="post" className="mt-4 flex flex-wrap gap-2">
                <input type="hidden" name="reportId" value={r.id} />
                {r.kind !== "user" && (
                  <Button type="submit" name="_action" value="remove" variant="danger" disabled={busy}>
                    Remove it
                  </Button>
                )}
                <Button type="submit" name="_action" value="dismiss" variant="secondary" disabled={busy}>
                  {r.kind === "user" ? "Mark handled" : "Dismiss"}
                </Button>
              </Form>
            ) : (
              <p className="mt-3 text-sm text-muted">{reviewNote(r)}</p>
            )}
          </Card>
        ))}
      </div>
      {closed.length > 0 && (
        <section className="mt-8">
          <h2 className="mb-2 text-base font-semibold">Handled</h2>
          <ul className="divide-y divide-line rounded-2xl bg-surface shadow-card">
            {closed.map((r) => (
              <li key={r.id} className="flex items-center justify-between gap-3 px-5 py-3 text-sm">
                <span className="min-w-0 truncate">
                  {reportSubject(r)}: {REPORT_REASON_LABELS[r.reason]}
                </span>
                <Badge tone={r.status === "removed" ? "success" : "neutral"}>{handledLabel(r)}</Badge>
              </li>
            ))}
          </ul>
        </section>
      )}
    </Page>
  );
}

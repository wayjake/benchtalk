import { useTeamWords } from "~/hooks/useTeamWords";
import type { Route } from "./+types/team.practices-new";
import { useState } from "react";
import { Form, Link, data, redirect, useNavigation } from "react-router";
import { getUser } from "~/utils/auth.server";
import { requireTeamAccess } from "~/utils/team-access.server";
import { GameDatePicker } from "~/components/GameDateTimePickers";
import { PracticeDetailFields } from "~/components/PracticeFormFields";
import { createPractices } from "~/utils/schedule-edit.server";
import { addDays, dayOfWeek, todayISO } from "~/utils/dates";
import { Alert, Card, Page, PageHeader, buttonClass, labelClass, cx } from "~/components/ui";
import { ArrowsClockwise, CalendarBlank, Sneaker } from "@phosphor-icons/react";
import { teamIdFromCode } from "~/utils/team-access.server";
import { teamPath } from "~/utils/team-path";

export async function loader({ request, params }: Route.LoaderArgs) {
  const user = await getUser(request);
  const { team } = await requireTeamAccess((await teamIdFromCode(params.teamCode)), user.id);
  return data({ team });
}

export async function action({ request, params }: Route.ActionArgs) {
  const user = await getUser(request);
  const teamId = await teamIdFromCode(params.teamCode);
  const { team } = await requireTeamAccess(teamId, user.id);
  const result = await createPractices(team, user, await request.formData());
  if ("error" in result) return data({ error: result.error }, { status: 400 });
  return redirect(`${teamPath(params.teamCode)}/games`);
}

export function meta({}: Route.MetaArgs) {
  return [{ title: "Add practice - BenchTalk" }];
}

const WEEKDAYS = [
  { value: 1, label: "Mon" },
  { value: 2, label: "Tue" },
  { value: 3, label: "Wed" },
  { value: 4, label: "Thu" },
  { value: 5, label: "Fri" },
  { value: 6, label: "Sat" },
  { value: 0, label: "Sun" },
];

const choiceClass =
  "flex min-h-12 cursor-pointer items-center gap-2.5 rounded-lg border border-field bg-surface px-3 py-2.5 text-sm font-medium transition hover:bg-surface-2 has-[:checked]:border-primary has-[:checked]:bg-primary-soft has-[:checked]:text-primary-ink has-[:focus-visible]:ring-2 has-[:focus-visible]:ring-primary/30";

export default function NewPractice({ loaderData, actionData }: Route.ComponentProps) {
  const { team } = loaderData;
  const scheduleUrl = `${teamPath(team)}/games`;
  const w = useTeamWords();
  const [repeat, setRepeat] = useState<"once" | "weekly">("weekly");
  const navigation = useNavigation();
  const saving = navigation.state === "submitting";
  const today = todayISO();

  return (
    <Page width="narrow">
      <PageHeader
        back={{ to: scheduleUrl, label: "Schedule" }}
        title="Add practice"
        description={`${w.Families} get a notification and can RSVP right away.`}
      />

      {actionData?.error && <Alert className="mb-6">{actionData.error}</Alert>}

      <Card>
        <Form method="post" className="space-y-6 p-5 sm:p-6">
          <fieldset>
            <legend className={labelClass}>How often</legend>
            <div className="grid grid-cols-2 gap-3">
              <label className={choiceClass}>
                <input type="radio" name="repeat" value="weekly" checked={repeat === "weekly"} onChange={() => setRepeat("weekly")} className="h-4 w-4 accent-primary" />
                <ArrowsClockwise size={18} />
                Every week
              </label>
              <label className={choiceClass}>
                <input type="radio" name="repeat" value="once" checked={repeat === "once"} onChange={() => setRepeat("once")} className="h-4 w-4 accent-primary" />
                <CalendarBlank size={18} />
                Just once
              </label>
            </div>
          </fieldset>

          {repeat === "weekly" && (
            <fieldset>
              <legend className={labelClass}>On these days</legend>
              <div className="grid grid-cols-7 gap-1.5">
                {WEEKDAYS.map((d) => (
                  <label
                    key={d.value}
                    className={cx(choiceClass, "min-h-11 justify-center px-0 text-xs sm:text-sm [&>input]:sr-only")}
                  >
                    <input type="checkbox" name="weekday" value={d.value} defaultChecked={d.value === 2 || d.value === 4} />
                    {d.label}
                  </label>
                ))}
              </div>
            </fieldset>
          )}

          <div className={cx("grid grid-cols-1 gap-6", repeat === "weekly" && "md:grid-cols-2 md:gap-4")}>
            <div>
              <label htmlFor="startDate" className={labelClass}>{repeat === "weekly" ? "Starting" : "Date"}</label>
              <GameDatePicker id="startDate" name="startDate" required defaultValue={today} />
            </div>
            {repeat === "weekly" && (
              <div>
                <label htmlFor="endDate" className={labelClass}>Through</label>
                <GameDatePicker id="endDate" name="endDate" required defaultValue={addDays(today, 8 * 7 - dayOfWeek(today))} />
              </div>
            )}
          </div>

          <PracticeDetailFields defaults={{ startTime: "17:30", endTime: "19:00" }} arriveDefault={loaderData.team.practiceArriveMinutes} />

          <div className="flex flex-col-reverse gap-3 border-t border-line pt-5 sm:flex-row sm:justify-end">
            <Link to={scheduleUrl} className={buttonClass({ variant: "secondary", size: "lg" })}>
              Cancel
            </Link>
            <button type="submit" disabled={saving} className={buttonClass({ size: "lg" })}>
              <Sneaker size={20} weight="bold" />
              {saving ? "Adding…" : repeat === "weekly" ? "Add practices" : "Add practice"}
            </button>
          </div>
        </Form>
      </Card>
    </Page>
  );
}

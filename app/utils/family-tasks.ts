// The family To do list as the native apps get it (GET /api/v1/family/tasks).
// Pure: only whitelisted fields leave, never a coach's note or who confirmed.

import type { TaskState } from "./tasks.ts";

export type FamilyTaskIn = {
  taskId: string;
  teamId: string;
  teamName: string;
  title: string;
  details: string | null;
  link: string | null;
  dueDate: string | null;
  coachConfirms: boolean;
  state: TaskState;
  confirmed: boolean;
  playerIds: string[];
  kidNames: string[];
};

export type FamilyTaskJson = FamilyTaskIn & {
  // One task can show once per kid (unless it's per family), so the task id
  // alone doesn't name a row
  id: string;
};

export function familyTaskRowId(taskId: string, playerIds: string[]) {
  return `${taskId}:${[...playerIds].sort().join(",")}`;
}

export function familyTasksJson({
  tasks,
  today,
  kids,
}: {
  tasks: FamilyTaskIn[];
  today: string;
  kids: { teamId: string; teamKind: string }[];
}) {
  return {
    // The server's date, so "overdue" matches the web
    today,
    // Only adult teams: the tasks are the player's own ("you", not "your family")
    justMe: kids.length > 0 && kids.every((k) => k.teamKind === "adult"),
    multipleTeams: new Set(kids.map((k) => k.teamId)).size > 1,
    open: tasks.filter((t) => t.state === "open").length,
    tasks: tasks.map(
      (t): FamilyTaskJson => ({
        id: familyTaskRowId(t.taskId, t.playerIds),
        taskId: t.taskId,
        teamId: t.teamId,
        teamName: t.teamName,
        title: t.title,
        details: t.details,
        link: t.link,
        dueDate: t.dueDate,
        coachConfirms: t.coachConfirms,
        state: t.state,
        confirmed: t.confirmed,
        playerIds: t.playerIds,
        kidNames: t.kidNames,
      })
    ),
  };
}

import { db, players, type Team, type User } from "~/db";
import { and, eq } from "drizzle-orm";
import { currentPlayer } from "~/utils/guests.server";
import { todayISO } from "~/utils/dates";
import { teamKindOf, teamWords } from "~/utils/team-words";
import { listFamilies } from "~/utils/parent-invites.server";
import { getOrCreateFamilyConversation } from "~/utils/messages.server";
import { coachFromAddress, isEmailConfigured, isFamilyDeliveryRedirected } from "~/utils/email.server";
import { MAX_BODY, MAX_SUBJECT } from "~/utils/announcements";
import { countTasksToConfirm, getTaskBoard, getTaskDetail, taskDraftFor } from "~/utils/tasks.server";
import { assignPlayers, deleteTask, setConfirmed, setNote, unassignPlayers } from "~/utils/tasks.core";
import { openTaskFamilies, remindTasks, sendTaskReminderTest } from "~/utils/task-reminders.server";
import { remindFormJson, taskBoardJson, taskDetailJson } from "~/utils/tasks-json";

// Coach Tasks, shared by the web's Tasks pages (team.tasks*.tsx) and the
// apps' /api/v1/teams/:teamId/tasks routes, so both change tasks the same way.
// The rules themselves are in tasks.core.ts; the apps' JSON in tasks-json.ts.

type StaffTeam = Pick<Team, "id" | "code" | "name" | "kind">;

export function appOrigin(request: Request) {
  return process.env.APP_URL?.replace(/\/$/, "") || new URL(request.url).origin;
}

export const REMIND_DEFAULTS = {
  subject: "Still to do",
  body: "Hi everyone,\n\nThese are still open. Tap one to see it, or open your to do list to tick things off when they're done.\n\nThanks!",
};

export function rosterForTasks(teamId: string) {
  return db
    .select({ id: players.id, name: players.name })
    .from(players)
    .where(and(eq(players.teamId, teamId), currentPlayer()))
    .orderBy(players.name);
}

export async function taskBoardApiJson(team: StaffTeam) {
  const [board, roster, toConfirm] = await Promise.all([getTaskBoard(team.id), rosterForTasks(team.id), countTasksToConfirm(team.id)]);
  return taskBoardJson({ kind: teamKindOf(team.kind), today: todayISO(), tasks: board.tasks, families: board.families, players: roster, toConfirm });
}

export async function taskDetailApiJson(team: StaffTeam, taskId: string) {
  const detail = await getTaskDetail(team.id, taskId);
  if (!detail) return null;
  return taskDetailJson({ kind: teamKindOf(team.kind), today: todayISO(), ...detail });
}

export type PlayersChange = "confirm" | "unconfirm" | "assign" | "unassign" | "note";

// Confirm or take back, add or take players off, or a coach's note on one
// player. False when the task isn't on this team.
export async function changeTaskPlayers(
  teamId: string,
  userId: string,
  taskId: string,
  change: PlayersChange,
  playerIds: string[],
  note?: string | null
) {
  switch (change) {
    case "confirm":
    case "unconfirm": {
      const { task } = await setConfirmed(db, { teamId, taskId, playerIds, confirmed: change === "confirm", by: userId });
      return Boolean(task);
    }
    case "note":
      return playerIds[0] ? setNote(db, teamId, taskId, playerIds[0], note ?? "") : false;
    case "assign": {
      const detail = await getTaskDetail(teamId, taskId);
      if (!detail) return false;
      await assignPlayers(db, detail.task, playerIds);
      return true;
    }
    case "unassign": {
      const detail = await getTaskDetail(teamId, taskId);
      if (!detail) return false;
      await unassignPlayers(db, teamId, taskId, playerIds);
      return true;
    }
  }
}

export const removeTask = (teamId: string, taskId: string) => deleteTask(db, teamId, taskId);

// "Message" on the board: your own private thread with this family, and what
// they still have to do drafted for the box (null when nothing's open now)
export async function taskThread(teamId: string, userId: string, email: string) {
  const family = (await listFamilies(null, teamId)).find((f) => f.email === email.trim().toLowerCase());
  if (!family) return null;
  const conversation = await getOrCreateFamilyConversation(teamId, family.email, family.userIds[0], userId);
  return { conversation, family };
}

export async function taskMessage(request: Request, teamId: string, userId: string, email: string) {
  const thread = await taskThread(teamId, userId, email);
  if (!thread) return null;
  const draft = await taskDraftFor(request, teamId, thread.family.email, Boolean(thread.conversation.parentUserId));
  return { conversationId: thread.conversation.id, draft };
}

// ---------------------------------------------------------------------------
// Remind: round up what's still open, in each family's thread with you, by
// push and email as picked

export async function remindForm(team: StaffTeam, user: User) {
  const families = await openTaskFamilies(team.id);
  return {
    families,
    defaults: REMIND_DEFAULTS,
    from: coachFromAddress(user, team).header,
    emailConfigured: isEmailConfigured(),
    redirectedTo: isFamilyDeliveryRedirected() ? user.email : null,
  };
}

export async function remindFormApiJson(team: StaffTeam, user: User) {
  const form = await remindForm(team, user);
  return remindFormJson({ kind: teamKindOf(team.kind), ...form });
}

export type RemindInput = {
  test: boolean;
  subject: string;
  body: string;
  push: boolean;
  email: boolean;
  families: string[];
};

export type RemindResult =
  | { error: string; status: number }
  | { tested: true }
  | { counts: { messaged: number; emailed: number; failed: number; pushed: number } };

export async function remindAction(request: Request, team: StaffTeam, user: User, input: RemindInput): Promise<RemindResult> {
  const w = teamWords(teamKindOf(team.kind));
  const subject = input.subject.trim().slice(0, MAX_SUBJECT);
  const body = input.body.trim().slice(0, MAX_BODY);
  const familyEmails = input.families.map((e) => e.trim().toLowerCase());
  if (!subject || !body) return { error: "Add a subject and a message.", status: 400 };

  if (input.test) {
    if (!isEmailConfigured()) return { error: "Email isn't set up on this server.", status: 503 };
    const open = await openTaskFamilies(team.id);
    const sample = open.find((f) => familyEmails.includes(f.email)) ?? open[0];
    if (!sample) return { error: `No ${w.families} have anything open.`, status: 400 };
    const result = await sendTaskReminderTest({ teamId: team.id, coach: user, origin: appOrigin(request), subject, body, sample });
    return result.sent ? { tested: true } : { error: result.error ?? "The test didn't send.", status: 502 };
  }

  if (!input.push && !input.email) return { error: "Pick the app, email or both.", status: 400 };
  if (input.email && !isEmailConfigured()) return { error: "Email isn't set up on this server, so pick the app.", status: 503 };
  if (familyEmails.length === 0) return { error: `Pick at least one ${w.family}.`, status: 400 };

  const counts = await remindTasks({
    teamId: team.id,
    coach: user,
    origin: appOrigin(request),
    subject,
    body,
    push: input.push,
    email: input.email,
    familyEmails,
  });
  if (counts.messaged === 0) return { error: `None of those ${w.families} have anything open now.`, status: 400 };
  return { counts };
}

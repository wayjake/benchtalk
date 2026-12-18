// The apps' coach Tasks (tasks.staff): the board, one task's page and the
// Remind form, shaped like the web's team.tasks*.tsx. Pure, so the words and
// rules are unit tested; staff-tasks.server.ts loads the rows. A family's own
// To do is family-tasks.ts.

import { dueLabel, type TaskState } from "./tasks.ts";
import { teamWords, type TeamKind } from "./team-words.ts";

type Via = "app" | "link" | "coach" | "import" | null;

export type CellInput = {
  state: TaskState;
  confirmed: boolean;
  familyDoneAt: string | null;
  familyDoneVia: Via;
  confirmedAt: string | null;
};

export type TaskSummaryInput = {
  id: string;
  title: string;
  details: string | null;
  link: string | null;
  dueDate: string | null;
  perFamily: boolean;
  coachConfirms: boolean;
  assignAll: boolean;
  assigned: number;
  done: number;
  waiting: number;
  open: number;
};

export type BoardFamilyInput = {
  key: string;
  players: { id: string; name: string; jerseyNumber: number | null; cells: Record<string, CellInput> }[];
  parents: { email: string; name: string; onApp: boolean; open: number }[];
  open: number;
  waiting: number;
};

export type DetailRowInput = {
  playerId: string;
  name: string;
  jerseyNumber: number | null;
  family: string;
  cell: CellInput;
  familyDoneBy: string | null;
  confirmedBy: string | null;
  note: string | null;
};

// One player's mark in words, the web's statusText
export function statusText(state: TaskState, confirmed: boolean, via?: string | null, kind: TeamKind = "youth") {
  const w = teamWords(kind);
  if (state === "done" && confirmed) return via === "coach" ? "Done (checked by a coach)" : "Done and confirmed";
  if (state === "done") return `Done by the ${w.family}`;
  if (state === "waiting") return `${w.Family} says done, needs a coach to confirm`;
  return "Not done";
}

// What tapping a mark does next: confirming fills in the family side too, and
// taking a confirmation back clears it when only a coach had checked it
// (tasks.core.ts setConfirmed). Used to show the tap before the server answers.
export function afterTap(coachConfirms: boolean, cell: CellInput): CellInput {
  const confirmed = !cell.confirmed;
  const familyDoneAt = confirmed ? (cell.familyDoneAt ?? "now") : cell.familyDoneVia === "coach" ? null : cell.familyDoneAt;
  const familyDoneVia: Via = confirmed ? (cell.familyDoneVia ?? "coach") : cell.familyDoneVia === "coach" ? null : cell.familyDoneVia;
  const confirmedAt = confirmed ? "now" : null;
  const state: TaskState = confirmedAt ? "done" : !familyDoneAt ? "open" : coachConfirms ? "waiting" : "done";
  return { state, confirmed, familyDoneAt, familyDoneVia, confirmedAt };
}

const due = (dueDate: string | null, today: string) => {
  const label = dueLabel(dueDate, today);
  return label ? { text: label.text, overdue: label.overdue } : null;
};

function taskJson(t: Omit<TaskSummaryInput, "assigned" | "done" | "waiting" | "open">, today: string, kind: TeamKind) {
  return {
    id: t.id,
    title: t.title,
    details: t.details,
    link: t.link,
    dueDate: t.dueDate,
    due: due(t.dueDate, today),
    // No two players on an adult team share an email, so nothing fans out
    perFamily: kind === "adult" ? false : t.perFamily,
    coachConfirms: t.coachConfirms,
    assignAll: t.assignAll,
  };
}

const counts = (t: { assigned: number; done: number; waiting: number; open: number }) => ({
  assigned: t.assigned,
  done: t.done,
  waiting: t.waiting,
  open: t.open,
});

const markJson = (taskId: string, c: CellInput, kind: TeamKind) => ({
  taskId,
  state: c.state,
  confirmed: c.confirmed,
  via: c.familyDoneVia,
  label: statusText(c.state, c.confirmed, c.familyDoneVia, kind),
});

export function taskBoardJson({
  kind,
  today,
  tasks,
  families,
  players,
  toConfirm,
}: {
  kind: TeamKind;
  today: string;
  tasks: TaskSummaryInput[];
  families: BoardFamilyInput[];
  players: { id: string; name: string }[];
  toConfirm: number;
}) {
  const w = teamWords(kind);
  const adult = kind === "adult";
  return {
    today,
    adult,
    toConfirm,
    tasks: tasks.map((t) => ({ ...taskJson(t, today, kind), ...counts(t) })),
    families: families.map((f) => ({
      key: f.key,
      label: f.parents.length ? f.parents.map((p) => p.name).join(" · ") : adult ? "No email" : "No parent contact",
      open: f.open,
      waiting: f.waiting,
      players: f.players.map((p) => ({
        id: p.id,
        name: p.name,
        jerseyNumber: p.jerseyNumber,
        // In the board's task order; a task this player isn't on has no mark
        marks: tasks.filter((t) => p.cells[t.id]).map((t) => markJson(t.id, p.cells[t.id], kind)),
      })),
      // One Message button per parent who still has something open
      message: f.parents
        .filter((p) => p.open > 0)
        .map((p, _, all) => ({
          email: p.email,
          name: p.name,
          onApp: p.onApp,
          open: p.open,
          button: all.length > 1 ? `Message ${p.name.split(" ")[0]}` : "Message",
        })),
    })),
    players,
    words: { family: w.family, families: w.families, Family: w.Family, Families: w.Families },
  };
}

// "Done by Maria (email link)", "Confirmed by Jake": the times go separately so
// the app can say them its own way
export function detailRowJson(r: DetailRowInput, kind: TeamKind) {
  const w = teamWords(kind);
  const c = r.cell;
  const family =
    c.familyDoneAt && c.familyDoneVia !== "coach"
      ? {
          text:
            c.familyDoneVia === "import"
              ? "Marked done in the import"
              : `Done by ${r.familyDoneBy ?? `the ${w.family}`}${c.familyDoneVia === "link" ? " (email link)" : ""}`,
          at: c.familyDoneAt,
        }
      : null;
  const coach = c.confirmedAt ? { text: `Confirmed${r.confirmedBy ? ` by ${r.confirmedBy}` : ""}`, at: c.confirmedAt } : null;
  return {
    playerId: r.playerId,
    name: r.name,
    jerseyNumber: r.jerseyNumber,
    // "Garcia (Mia)": the parents on a youth player. An adult player is their own contact.
    family: kind === "adult" || !r.family ? null : r.family,
    state: c.state,
    confirmed: c.confirmed,
    via: c.familyDoneVia,
    status: statusText(c.state, c.confirmed, c.familyDoneVia, kind),
    familyDone: family,
    coachDone: coach,
    note: r.note,
  };
}

export function taskDetailJson({
  kind,
  today,
  task,
  summary,
  rows,
  unassigned,
}: {
  kind: TeamKind;
  today: string;
  task: Omit<TaskSummaryInput, "assigned" | "done" | "waiting" | "open">;
  summary: { assigned: number; done: number; waiting: number; open: number };
  rows: DetailRowInput[];
  unassigned: { id: string; name: string }[];
}) {
  const t = taskJson(task, today, kind);
  return {
    today,
    adult: kind === "adult",
    task: t,
    summary: counts(summary),
    scope: task.assignAll
      ? "Everyone on the roster, including players added later."
      : `${summary.assigned} picked ${summary.assigned === 1 ? "player" : "players"}.`,
    perFamilyNote: t.perFamily ? "Checking it for one kid checks it for their siblings." : null,
    // The filter chips: To confirm shows when the task needs a coach or anything waits
    filters: [
      ...(task.coachConfirms || summary.waiting > 0 ? [{ value: "confirm", label: "To confirm", count: summary.waiting }] : []),
      { value: "open", label: "Not done", count: summary.open },
      { value: "done", label: "Done", count: summary.done },
      { value: "all", label: "All", count: summary.assigned },
    ],
    startFilter: summary.waiting > 0 ? "confirm" : "all",
    rows: rows.map((r) => detailRowJson(r, kind)),
    unassigned,
  };
}

// The Remind form: families with something still open, and what each has open
export function remindFormJson({
  kind,
  families,
  defaults,
  from,
  emailConfigured,
  redirectedTo,
}: {
  kind: TeamKind;
  families: { email: string; label: string; onApp: boolean; tasks: { title: string; kidNames: string[] }[] }[];
  defaults: { subject: string; body: string };
  from: string;
  emailConfigured: boolean;
  redirectedTo: string | null;
}) {
  const w = teamWords(kind);
  return {
    families: families.map((f) => {
      const titles = f.tasks.map((t) => (t.kidNames.length > 0 ? `${t.title} (${t.kidNames.join(", ")})` : t.title));
      const more = Math.max(0, titles.length - 3);
      return {
        email: f.email,
        label: f.label,
        onApp: f.onApp,
        open: titles.length,
        summary: `${titles.length} open: ${titles.slice(0, 3).join(", ")}${more > 0 ? ` and ${more} more` : ""}${f.onApp ? "" : " · not on the app"}`,
      };
    }),
    defaults,
    from,
    emailConfigured,
    redirectedTo,
    hint: `Each ${w.family} gets a card in their thread with you that lists their open tasks and opens each one. The card works for ${w.families} who aren't on the app.`,
    words: { family: w.family, families: w.families },
  };
}

// The line the web shows on Tasks after a send
export function remindedText(counts: { messaged: number; failed: number }, kind: TeamKind) {
  const w = teamWords(kind);
  const head = counts.messaged === 0 ? "Nobody was messaged." : `Messaged ${counts.messaged} ${counts.messaged === 1 ? w.family : w.families}.`;
  const tail = counts.failed > 0 ? ` ${counts.failed} ${counts.failed === 1 ? "email" : "emails"} didn't send. Check the Messages tab.` : "";
  return head + tail;
}

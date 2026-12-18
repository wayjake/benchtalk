// The staff Reports page as JSON for the apps (GET /api/v1/teams/:teamId/reports),
// in the web's words, so the apps carry none of its rules: what can be removed,
// what Dismiss is called, and who can act. Pure and unit tested; the rows come
// from listReports (moderation.server.ts), which the web page reads too.

import { REPORT_REASON_LABELS, type ReportReason, type ReportTarget } from "./moderation.ts";

export const REPORT_KIND_LABELS: Record<ReportTarget, string> = { message: "Message", post: "Post", comment: "Comment", user: "Person" };

/** A row from listReports */
export type ReportRow = {
  id: string;
  kind: ReportTarget;
  reason: ReportReason;
  details: string | null;
  excerpt: string | null;
  authorName: string | null;
  reporterName: string;
  status: "open" | "removed" | "dismissed";
  createdAt: string;
  /** It's about the staff member looking */
  aboutViewer: boolean;
  /** It's about someone on the team's staff (the viewer included): only BenchTalk acts on it */
  aboutStaff: boolean;
};

/** Staff can act on a report unless it's about one of them (decided 2026-12-18) */
export function canResolveReport(r: Pick<ReportRow, "aboutStaff">) {
  return !r.aboutStaff;
}

/** Why there are no buttons: null when staff can act on it */
export function reviewNote(r: Pick<ReportRow, "aboutViewer" | "aboutStaff">) {
  if (r.aboutViewer) return "This report is about you, so BenchTalk reviews it.";
  if (r.aboutStaff) return "This report is about someone on the team's staff, so BenchTalk reviews it.";
  return null;
}

/** What was reported: "Message by Jordan Kim", "Post" (author gone), or "About Jordan Kim" for a person */
export function reportSubject(r: Pick<ReportRow, "kind" | "authorName">) {
  if (r.kind === "user") return `About ${r.authorName ?? "someone on the team"}`;
  return `${REPORT_KIND_LABELS[r.kind]}${r.authorName ? ` by ${r.authorName}` : ""}`;
}

export function reportJson(r: ReportRow) {
  const canResolve = canResolveReport(r);
  return {
    id: r.id,
    kind: r.kind,
    reason: r.reason,
    reasonLabel: REPORT_REASON_LABELS[r.reason],
    /** A child may be at risk: shown in the danger colour */
    urgent: r.reason === "safety",
    /** "Message by Jordan Kim · reported by Maria Lopez"; the app adds when */
    byline: `${reportSubject(r)} · reported by ${r.reporterName}`,
    excerpt: r.excerpt,
    details: r.details,
    createdAt: r.createdAt,
    /** False when it's about someone on the staff: show `reviewNote` instead of the buttons */
    canResolve,
    reviewNote: reviewNote(r),
    /** Remove takes the message, post or comment down for everyone; a person can't be removed */
    canRemove: canResolve && r.kind !== "user",
    removeLabel: "Remove it",
    dismissLabel: r.kind === "user" ? "Mark handled" : "Dismiss",
  };
}

/** How a closed report ended: Removed, Dismissed, or Handled for a person (Mark handled) */
export function handledLabel(r: Pick<ReportRow, "kind" | "status">) {
  if (r.status === "removed") return "Removed";
  return r.kind === "user" ? "Handled" : "Dismissed";
}

export function handledReportJson(r: ReportRow) {
  return {
    id: r.id,
    kind: r.kind,
    line: `${reportSubject(r)}: ${REPORT_REASON_LABELS[r.reason]}`,
    status: r.status,
    statusLabel: handledLabel(r),
  };
}

export function reportsJson(rows: ReportRow[]) {
  return {
    open: rows.filter((r) => r.status === "open").map(reportJson),
    handled: rows.filter((r) => r.status !== "open").map(handledReportJson),
    words: {
      intro: "Messages, posts and people someone on the team reported. Remove what breaks the rules; it's gone for everyone.",
      emptyTitle: "Nothing to look at",
      empty: "When someone reports a message, post or comment, it shows up here and staff get a notification.",
      handled: "Handled",
      removeConfirm: "Remove it for everyone? This can't be undone.",
    },
  };
}

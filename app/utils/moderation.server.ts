import { and, desc, eq, inArray, or, sql, type SQL } from "drizzle-orm";
import type { SQLiteColumn } from "drizzle-orm/sqlite-core";
import { contentReports, db, messages, postComments, posts, teams, userBlocks, users } from "~/db";
import { escapeHtml, isEmailConfigured, sendEmail } from "~/utils/email.server";
import { getCoachUserIds } from "~/utils/family.server";
import { deletePost, feedRole } from "~/utils/feed.server";
import { logEvent } from "~/utils/log.server";
import { getConversationAccess, removeReportedMessage } from "~/utils/messages.server";
import { REPORT_REASON_LABELS, reportExcerpt, type ReportReason, type ReportTarget } from "~/utils/moderation";
import { sendPush } from "~/utils/push.server";
import { teamPath } from "~/utils/team-path";

// Reports and blocks for chat and the feed (rules in utils/moderation.ts).
// App Review 1.2 and Google Play's UGC policy both require them in the apps;
// the web uses the same functions.

// --- Blocks ----------------------------------------------------------------------

/**
 * For a read query: leaves out rows whose author the viewer has blocked.
 * `authorColumn` is the column holding the author's user id.
 */
export function notBlockedBy(viewerId: string, authorColumn: SQLiteColumn): SQL {
  return sql`not exists (select 1 from user_blocks b where b.blocker_id = ${viewerId} and b.blocked_id = ${authorColumn})`;
}

/** The people in `userIds` who haven't blocked `senderId`: who a push from them may reach */
export async function withoutBlockersOf(senderId: string | null | undefined, userIds: string[]) {
  if (!senderId || userIds.length === 0) return userIds;
  const rows = await db
    .select({ id: userBlocks.blockerId })
    .from(userBlocks)
    .where(and(eq(userBlocks.blockedId, senderId), inArray(userBlocks.blockerId, userIds)));
  const blockers = new Set(rows.map((r) => r.id));
  return userIds.filter((id) => !blockers.has(id));
}

/** True when either has blocked the other: then neither can start a private thread or group with the other */
export async function blockedEitherWay(a: string, b: string) {
  const [row] = await db
    .select({ id: userBlocks.id })
    .from(userBlocks)
    .where(or(
      and(eq(userBlocks.blockerId, a), eq(userBlocks.blockedId, b)),
      and(eq(userBlocks.blockerId, b), eq(userBlocks.blockedId, a))
    ))
    .limit(1);
  return Boolean(row);
}

export async function blockUser(blockerId: string, blockedId: string) {
  if (blockerId === blockedId) return false;
  const [target] = await db.select({ id: users.id }).from(users).where(eq(users.id, blockedId)).limit(1);
  if (!target) return false;
  await db.insert(userBlocks).values({ blockerId, blockedId }).onConflictDoNothing();
  logEvent("moderation.block", {});
  return true;
}

export async function unblockUser(blockerId: string, blockedId: string) {
  await db.delete(userBlocks).where(and(eq(userBlocks.blockerId, blockerId), eq(userBlocks.blockedId, blockedId)));
}

/** Everyone this person has blocked, newest first, for Settings */
export async function listBlocked(blockerId: string) {
  const rows = await db
    .select({ id: users.id, name: users.name, email: users.email, at: userBlocks.createdAt })
    .from(userBlocks)
    .innerJoin(users, eq(userBlocks.blockedId, users.id))
    .where(eq(userBlocks.blockerId, blockerId))
    .orderBy(desc(userBlocks.id));
  return rows.map((r) => ({ id: r.id, name: r.name || r.email.split("@")[0], blockedAt: r.at }));
}

// --- Reports ---------------------------------------------------------------------

type Target = { teamId: string | null; authorId: string | null; text: string | null };

// What's being reported, if the reporter can see it. Null when it's gone or
// they can't (a report is never a way to learn about content you can't read).
async function findTarget(kind: ReportTarget, targetId: string, reporterId: string, teamId: string | null): Promise<Target | null> {
  if (kind === "message") {
    const [m] = await db
      .select({ conversationId: messages.conversationId, senderId: messages.senderId, body: messages.body })
      .from(messages)
      .where(eq(messages.id, targetId))
      .limit(1);
    if (!m) return null;
    const access = await getConversationAccess(m.conversationId, reporterId);
    if (!access) return null;
    return { teamId: access.conversation.teamId, authorId: m.senderId, text: m.body };
  }
  if (kind === "post") {
    const [p] = await db.select().from(posts).where(eq(posts.id, targetId)).limit(1);
    if (!p || !(await feedRole(reporterId, p.teamId))) return null;
    return { teamId: p.teamId, authorId: p.authorId, text: p.caption || "(photos or videos)" };
  }
  if (kind === "comment") {
    const [c] = await db
      .select({ teamId: posts.teamId, userId: postComments.userId, body: postComments.body })
      .from(postComments)
      .innerJoin(posts, eq(postComments.postId, posts.id))
      .where(eq(postComments.id, targetId))
      .limit(1);
    if (!c || !(await feedRole(reporterId, c.teamId))) return null;
    return { teamId: c.teamId, authorId: c.userId, text: c.body };
  }
  // A person: on a team both are on, when one is given
  const [u] = await db.select({ id: users.id }).from(users).where(eq(users.id, targetId)).limit(1);
  if (!u) return null;
  if (teamId && !((await feedRole(reporterId, teamId)) && (await feedRole(targetId, teamId)))) return null;
  return { teamId, authorId: targetId, text: null };
}

export async function reportContent(input: {
  reporterId: string;
  kind: ReportTarget;
  targetId: string;
  reason: ReportReason;
  details: string | null;
  teamId?: string | null;
}) {
  const target = await findTarget(input.kind, input.targetId, input.reporterId, input.teamId ?? null);
  if (!target) return null;
  if (target.authorId === input.reporterId) return null;

  const [report] = await db
    .insert(contentReports)
    .values({
      teamId: target.teamId,
      reporterId: input.reporterId,
      targetKind: input.kind,
      targetId: input.targetId,
      targetUserId: target.authorId,
      reason: input.reason,
      details: input.details,
      excerpt: reportExcerpt(target.text),
    })
    .returning({ id: contentReports.id });
  logEvent("moderation.report", { kind: input.kind, reason: input.reason });

  await Promise.all([tellStaff(report.id, target, input.reporterId), tellBenchTalk(report.id, target, input)]);
  return report.id;
}

// A push to the team's staff, except whoever it's about
async function tellStaff(reportId: string, target: Target, reporterId: string) {
  if (!target.teamId) return;
  const [team] = await db.select({ code: teams.code, name: teams.name }).from(teams).where(eq(teams.id, target.teamId)).limit(1);
  if (!team) return;
  const staff = (await getCoachUserIds(target.teamId)).filter((id) => id !== target.authorId && id !== reporterId);
  await sendPush(staff, "team", {
    title: `Something was reported · ${team.name}`,
    body: "Take a look and remove it if it breaks the rules.",
    url: teamPath(team, "reports"),
    tag: `report-${reportId}`,
  });
}

// An email to BenchTalk (REPORTS_EMAIL), so a report about a coach isn't left
// only to that coach. Without the address or email set up, it's only logged.
async function tellBenchTalk(reportId: string, target: Target, input: { kind: ReportTarget; reason: ReportReason; details: string | null }) {
  const to = process.env.REPORTS_EMAIL;
  if (!to || !isEmailConfigured()) return;
  const [team] = target.teamId
    ? await db.select({ name: teams.name, code: teams.code }).from(teams).where(eq(teams.id, target.teamId)).limit(1)
    : [];
  const lines = [
    `Report ${reportId}`,
    `What: a ${input.kind}`,
    `Why: ${REPORT_REASON_LABELS[input.reason]}`,
    `Team: ${team ? `${team.name} (${team.code})` : "none"}`,
    `Reported content: ${reportExcerpt(target.text) ?? "(none)"}`,
    `Their words: ${input.details ?? "(none)"}`,
  ];
  await sendEmail({
    to,
    subject: `${input.reason === "safety" ? "Urgent: " : ""}BenchTalk report: ${REPORT_REASON_LABELS[input.reason]}`,
    text: lines.join("\n"),
    html: `<p>${lines.map(escapeHtml).join("<br>")}</p>`,
  });
}

export type ReportView = {
  id: string;
  kind: ReportTarget;
  reason: ReportReason;
  details: string | null;
  excerpt: string | null;
  authorName: string | null;
  reporterName: string;
  status: "open" | "removed" | "dismissed";
  createdAt: string;
  aboutViewer: boolean;
  /** About someone on the team's staff: BenchTalk handles those (canResolveReport) */
  aboutStaff: boolean;
};

/** A team's reports for its staff: open ones first, then the last 30 handled */
export async function listReports(teamId: string, viewerId: string): Promise<ReportView[]> {
  const author = sql<string | null>`(select coalesce(u.name, u.email) from users u where u.id = ${contentReports.targetUserId})`;
  const reporter = sql<string>`(select coalesce(u.name, u.email) from users u where u.id = ${contentReports.reporterId})`;
  const columns = {
    id: contentReports.id,
    kind: contentReports.targetKind,
    reason: contentReports.reason,
    details: contentReports.details,
    excerpt: contentReports.excerpt,
    authorId: contentReports.targetUserId,
    authorName: author,
    reporterName: reporter,
    status: contentReports.status,
    createdAt: contentReports.createdAt,
  };
  const [open, done, staff] = await Promise.all([
    db.select(columns).from(contentReports).where(and(eq(contentReports.teamId, teamId), eq(contentReports.status, "open"))).orderBy(desc(contentReports.id)),
    db.select(columns).from(contentReports).where(and(eq(contentReports.teamId, teamId), sql`${contentReports.status} <> 'open'`)).orderBy(desc(contentReports.id)).limit(30),
    getCoachUserIds(teamId),
  ]);
  const staffIds = new Set(staff);
  return [...open, ...done].map(({ authorId, ...r }) => ({
    ...r,
    aboutViewer: authorId === viewerId,
    aboutStaff: authorId === viewerId || (authorId !== null && staffIds.has(authorId)),
  }));
}

export async function countOpenReports(teamId: string) {
  const [{ n }] = await db
    .select({ n: sql<number>`count(*)` })
    .from(contentReports)
    .where(and(eq(contentReports.teamId, teamId), eq(contentReports.status, "open")));
  return n;
}

/**
 * Staff remove what was reported (a message is wiped to a placeholder, a post
 * or comment is deleted) or dismiss the report. Every open report on the same
 * thing is closed with it. Staff can't act on a report about anyone on the
 * team's staff, themselves included: BenchTalk handles those (REPORTS_EMAIL;
 * decided 2026-12-18). Says what happened: done, or why not (no such report
 * on this team, it's closed already, or it's about staff).
 */
export async function resolveReport(
  teamId: string,
  reportId: string,
  staffId: string,
  action: "remove" | "dismiss"
): Promise<"done" | "missing" | "closed" | "staff"> {
  const [report] = await db
    .select()
    .from(contentReports)
    .where(and(eq(contentReports.id, reportId), eq(contentReports.teamId, teamId)))
    .limit(1);
  if (!report) return "missing";
  if (report.status !== "open") return "closed";
  if (report.targetUserId && (report.targetUserId === staffId || (await getCoachUserIds(teamId)).includes(report.targetUserId))) return "staff";

  const removing = action === "remove" && report.targetKind !== "user";
  if (removing) {
    if (report.targetKind === "message") await removeReportedMessage(report.targetId);
    if (report.targetKind === "post") {
      const [p] = await db.select({ teamId: posts.teamId }).from(posts).where(eq(posts.id, report.targetId)).limit(1);
      if (p?.teamId === teamId) await deletePost(report.targetId);
    }
    if (report.targetKind === "comment") await db.delete(postComments).where(eq(postComments.id, report.targetId));
  }
  await db
    .update(contentReports)
    .set({ status: removing ? "removed" : "dismissed", resolvedBy: staffId, resolvedAt: new Date().toISOString() })
    .where(and(
      eq(contentReports.teamId, teamId),
      eq(contentReports.targetKind, report.targetKind),
      eq(contentReports.targetId, report.targetId),
      eq(contentReports.status, "open")
    ));
  logEvent("moderation.resolve", { action: removing ? "removed" : "dismissed", kind: report.targetKind });
  return "done";
}

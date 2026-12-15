import { z } from "zod";
import { eq } from "drizzle-orm";
import { db, users } from "~/db";
import { apiError, apiRoute, readBody } from "~/utils/api.server";
import { requireStaffEvent } from "~/utils/staff-event-api.server";
import { isEmailConfigured, isFamilyDeliveryRedirected } from "~/utils/email.server";
import { MAX_BODY, MAX_SUBJECT } from "~/utils/announcements";
import { remindWaiting, reminderDefaults, waitingFamilies } from "~/utils/event-reminders.server";
import { teamKindOf, teamWords } from "~/utils/team-words";
import { todayISO } from "~/utils/dates";

// Remind who hasn't answered (schedule.event), as the web's Remind page
// (team.rsvps.remind.tsx) does it, through event-reminders.server.ts.
//
// GET /api/v1/teams/:teamId/events/:eventType/:eventId/remind -> 200
//   { open, families: [{ key, label, waitingNames, onApp }], unreachable,
//     subject, body, emailConfigured, testMode }
// POST { subject, body, push, email, families: [key] } -> 200 { messaged, failed, message }
//   Each family gets the message in its private thread with the sender, plus a
//   push and/or an email. Outside production the email goes to the sender
//   instead (`testMode`). 400 once the event is over or cancelled, or when none
//   of the families picked is still waiting.
export const loader = apiRoute("teams.event.remind", async (ctx) => {
  const { team, event } = await requireStaffEvent(ctx);
  const { families, unreachable } = await waitingFamilies(team.id, event);
  const defaults = reminderDefaults(event);
  return Response.json({
    open: !event.cancelled && event.date >= todayISO(),
    families: families.map((f) => ({ key: f.email, label: f.label, waitingNames: f.waitingNames, onApp: f.onApp })),
    unreachable,
    subject: defaults.subject,
    body: defaults.body,
    emailConfigured: isEmailConfigured(),
    testMode: isFamilyDeliveryRedirected(),
  });
});

const Body = z.object({
  subject: z.string(),
  body: z.string(),
  push: z.boolean(),
  email: z.boolean(),
  families: z.array(z.string()),
});

export const action = apiRoute("teams.event.remind.send", async (ctx) => {
  if (ctx.request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const { user, team, event } = await requireStaffEvent(ctx);
  const b = await readBody(ctx.request, Body); // after the staff check, so a bad body never answers first
  const subject = b.subject.trim().slice(0, MAX_SUBJECT);
  const body = b.body.trim().slice(0, MAX_BODY);
  const w = teamWords(teamKindOf(team.kind));

  if (!subject || !body) return apiError(400, "bad_request", "Add a subject and a message.");
  if (event.cancelled || event.date < todayISO()) return apiError(400, "bad_request", "This event is over or cancelled.");
  if (!b.push && !b.email) return apiError(400, "bad_request", "Pick the app, email or both.");
  if (b.email && !isEmailConfigured()) return apiError(400, "bad_request", "Email isn't set up on this server, so pick the app.");
  if (b.families.length === 0) return apiError(400, "bad_request", `Pick at least one ${w.family}.`);

  // The sender's whole row: their name and sending address go on the email
  const [coach] = await db.select().from(users).where(eq(users.id, user.id)).limit(1);
  const origin = process.env.APP_URL?.replace(/\/$/, "") || new URL(ctx.request.url).origin;
  const counts = await remindWaiting({ teamId: team.id, origin, event, coach, subject, body, push: b.push, email: b.email, familyEmails: b.families });
  if (counts.messaged === 0) return apiError(400, "bad_request", `None of those ${w.families} are still waiting on this event.`);
  const message =
    `Messaged ${counts.messaged} ${counts.messaged === 1 ? w.family : w.families}.` +
    (counts.failed > 0 ? ` ${counts.failed} ${counts.failed === 1 ? "email" : "emails"} didn't send. Check Messages.` : "");
  return Response.json({ messaged: counts.messaged, failed: counts.failed, message });
});

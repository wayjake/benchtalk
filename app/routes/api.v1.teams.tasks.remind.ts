import { z } from "zod";
import { apiError, apiRoute, readBody } from "~/utils/api.server";
import { requireAnnouncer } from "~/utils/announcement-api.server";
import { remindAction, remindFormApiJson } from "~/utils/staff-tasks.server";
import { remindedText } from "~/utils/tasks-json";
import { teamKindOf } from "~/utils/team-words";

// Remind about tasks (tasks.staff), the web's team.tasks.remind.tsx.
//
// GET  /api/v1/teams/:teamId/tasks/remind -> 200 { families, defaults, from, emailConfigured, redirectedTo, hint, words }
// POST /api/v1/teams/:teamId/tasks/remind { subject, body, push, email, families, test? } -> 200 { message, counts } or { tested: true }
//
// `families` are those with something still open (a task waiting on a coach
// doesn't count), by email. Sending puts the message in each picked family's
// thread with you, with a card listing their open tasks, and a push and an
// email as picked; `test` emails only you, as one of them would get it. Email
// is sent, so the app never retries it. `redirectedTo` is set outside
// production, where family email goes to you instead. A refusal is 400 (503
// when email isn't set up here) with a message to show.
const Body = z.object({
  subject: z.string().max(1000),
  body: z.string().max(20000),
  push: z.boolean().optional(),
  email: z.boolean().optional(),
  families: z.array(z.string().max(320)).max(200),
  test: z.boolean().optional(),
});

export const loader = apiRoute("teams.tasks.remind", async ({ request, params, client }) => {
  // Any staff member, with their whole account (the from address uses it)
  const { user, team } = await requireAnnouncer(request, client, params.teamId);
  return Response.json(await remindFormApiJson(team, user));
});

export const action = apiRoute("teams.tasks.remind.send", async ({ request, params, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  // Any staff member, with their whole account (the from address uses it)
  const { user, team } = await requireAnnouncer(request, client, params.teamId);
  const b = await readBody(request, Body);
  const result = await remindAction(request, team, user, {
    test: b.test === true,
    subject: b.subject,
    body: b.body,
    push: b.push === true,
    email: b.email === true,
    families: b.families,
  });
  if ("error" in result) return apiError(result.status, result.status >= 500 ? "server_error" : "bad_request", result.error);
  if ("tested" in result) return Response.json({ tested: true });
  return Response.json({ message: remindedText(result.counts, teamKindOf(team.kind)), counts: result.counts });
});

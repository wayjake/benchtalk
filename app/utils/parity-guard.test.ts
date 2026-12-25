// The parity catalog (features.ts) is the one list of what BenchTalk does and
// where each piece stands on web, iOS and Android. It only stays true if a new
// page gets placed in it, so this test makes every route file in app/routes.ts
// say which catalog features it serves, or why it isn't a feature of its own.
// A new route fails here until it's listed below.
//
// It can't see a feature added inside an existing page (a new button, a new
// reminder): the rule in CLAUDE.md covers those.
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { FEATURES } from "./features.ts";

const APP = join(import.meta.dirname, "..");

/** The feature ids a route serves, or why it isn't a feature (plumbing, a layout, marketing) */
const ROUTES: Record<string, string[] | string> = {
  // Public and marketing
  "routes/marketing.tsx": "marketing layout: nav and footer",
  "routes/home.tsx": "marketing home page",
  "routes/well-known.ts": "plumbing: .well-known files (the iPhone app's Universal Links file serves auth.join-invite)",
  "routes/changelog.tsx": "marketing: what's new",
  "routes/start.tsx": ["auth.signup", "auth.join-invite"],
  "routes/clubs.tsx": "marketing: clubs lead form",
  "routes/public.game.tsx": ["lineups.share-link"],
  "routes/delete-account.tsx": ["account.delete"],
  "routes/privacy.tsx": ["account.legal"],
  "routes/terms.tsx": ["account.legal"],
  "routes/support.tsx": ["account.legal"],
  "routes/child-safety.tsx": ["account.legal"],
  "routes/guest-ended.tsx": "an end page for families whose guest access ran out",

  // Links from email, no sign-in
  "routes/invite.tsx": ["settings.staff"],
  "routes/join.tsx": ["auth.join-invite"],
  "routes/ack.tsx": ["announcements.got-it"],
  "routes/todo.tsx": ["tasks.family"],
  "routes/pay.tsx": ["finances.family"],
  "routes/cal.ts": ["schedule.calendar-feed"],

  // Signing in
  "routes/user.tsx": "layout",
  "routes/user.signup.tsx": ["auth.signup"],
  "routes/user.login.tsx": ["auth.password"],
  "routes/user.logout.tsx": "plumbing: signs out",
  "routes/user.forgot-password.tsx": ["auth.password"],
  "routes/user.reset-password.tsx": ["auth.password"],
  "routes/user.magic-link.tsx": ["auth.email-code"],
  "routes/user.magic-link.token.tsx": ["auth.email-code", "auth.email-link"],

  // JSON endpoints the web pages call
  "routes/api.uploadthing.ts": "plumbing: uploads",
  "api/ai-lineup/route.ts": ["lineups.assistant"],
  "api/roster-import/route.ts": ["roster.import"],
  "routes/api.push.ts": ["account.push"],
  "routes/api.realtime-token.ts": "plumbing: realtime tokens",
  "routes/api.email-webhook.ts": "plumbing: Resend events and received email",
  "routes/api.tours.ts": ["account.tours"],
  "routes/api.client-log.ts": "plumbing: browser error logs",
  "routes/api.feed.ts": ["feed.view", "feed.post"],
  "routes/api.feed-post.ts": ["feed.view"],

  // The native apps' API (docs/api/v1/README.md)
  "routes/api.v1.config.ts": "plumbing: tells the apps what's on",
  "routes/api.v1.auth.password.ts": ["auth.password"],
  "routes/api.v1.auth.email-code.ts": ["auth.email-code"],
  "routes/api.v1.auth.email-code.verify.ts": ["auth.email-code"],
  "routes/api.v1.auth.logout.ts": "plumbing: signs a device out",
  "routes/api.v1.me.ts": ["account.sides", "account.teams"],
  "routes/api.v1.account.ts": ["account.settings"],
  "routes/api.v1.account.notifications.ts": ["account.settings"],
  "routes/api.v1.account.calendar.ts": ["schedule.calendar-feed"],
  "routes/api.v1.account.delete.ts": ["account.delete"],
  "routes/api.v1.push.device.ts": ["account.push"],
  "routes/api.v1.push.send-test.ts": ["account.push"],
  "routes/api.v1.reports.ts": ["messages.report-block"],
  "routes/api.v1.blocks.ts": ["messages.report-block"],
  "routes/api.v1.terms.ts": ["account.terms"],
  "routes/api.v1.family.schedule.ts": ["schedule.family", "schedule.rsvp", "schedule.jobs"],
  "routes/api.v1.family.tasks.ts": ["tasks.family"],
  "routes/api.v1.teams.finances.ts": ["finances.overview", "finances.record-payment"],
  "routes/api.v1.teams.finances.member.ts": ["finances.overview", "finances.record-payment"],
  "routes/api.v1.teams.finances.invoices.ts": ["finances.invoices"],
  "routes/api.v1.teams.settings.ts": ["settings.team", "settings.staff"],
  "routes/api.v1.teams.finances.expenses.ts": ["finances.expenses"],
  "routes/api.v1.teams.finances.expenses.expense.ts": ["finances.expenses"],
  "routes/api.v1.teams.tasks.ts": ["tasks.staff"],
  "routes/api.v1.teams.tasks.message.ts": ["tasks.staff"],
  "routes/api.v1.teams.tasks.remind.ts": ["tasks.staff"],
  "routes/api.v1.teams.tasks.task.ts": ["tasks.staff"],
  "routes/api.v1.teams.tasks.players.ts": ["tasks.staff"],
  "routes/api.v1.family.household.ts": ["roster.household"],
  "routes/api.v1.family.finances.ts": ["finances.family"],
  "routes/api.v1.family.finances.claims.ts": ["finances.family"],
  "routes/api.v1.family.finances.claims.claim.ts": ["finances.family"],
  "routes/api.v1.feed.ts": ["feed.view"],
  "routes/api.v1.feed.post.ts": ["feed.view"],
  "routes/api.v1.feed.post.like.ts": ["feed.view"],
  "routes/api.v1.feed.post.comments.ts": ["feed.view"],
  "routes/api.v1.feed.post.comment.ts": ["feed.view"],
  "routes/api.v1.feed.posts.ts": ["feed.post"],
  "routes/api.v1.feed.uploads.ts": ["feed.post"],
  "routes/api.v1.feed.uploads.discard.ts": ["feed.post"],
  "routes/api.v1.rsvps.ts": ["schedule.rsvp"],
  "routes/api.v1.jobs.spots.ts": ["schedule.jobs"],
  "routes/api.v1.jobs.spots.signup.ts": ["schedule.jobs"],
  "routes/api.v1.family.conversations.ts": ["messages.inbox", "messages.groups"],
  "routes/api.v1.family.people.ts": ["messages.groups"],
  "routes/api.v1.teams.home.ts": ["schedule.overview"],
  "routes/api.v1.teams.schedule.ts": ["schedule.staff"],
  "routes/api.v1.teams.conversations.ts": ["messages.staff", "messages.groups", "messages.channels"],
  "routes/api.v1.teams.emails-to-sort.ts": ["messages.email-sorting"],
  "routes/api.v1.teams.emails-to-sort.email.ts": ["messages.email-sorting"],
  "routes/api.v1.teams.family-notes.ts": ["messages.email-sorting"],
  "routes/api.v1.teams.family-notes.note.ts": ["messages.email-sorting"],
  "routes/api.v1.teams.channels.ts": ["messages.channels"],
  "routes/api.v1.teams.announcements.ts": ["announcements.tracker", "announcements.compose"],
  "routes/api.v1.teams.announcements.new.ts": ["announcements.compose"],
  "routes/api.v1.teams.announcements.send-test.ts": ["announcements.compose"],
  "routes/api.v1.teams.announcements.detail.ts": ["announcements.tracker"],
  "routes/api.v1.teams.announcements.remind.ts": ["announcements.tracker"],
  "routes/api.v1.teams.announcements.retry.ts": ["announcements.tracker"],
  "routes/api.v1.teams.people.ts": ["messages.staff", "messages.groups"],
  "routes/api.v1.teams.games.ts": ["schedule.staff"],
  "routes/api.v1.teams.games.new.ts": ["schedule.staff"],
  "routes/api.v1.teams.games.game.ts": ["schedule.staff"],
  "routes/api.v1.teams.games.lineup.ts": ["lineups.planner", "lineups.share-link"],
  "routes/api.v1.teams.practices.ts": ["schedule.staff"],
  "routes/api.v1.teams.practices.new.ts": ["schedule.staff"],
  "routes/api.v1.teams.practices.practice.ts": ["schedule.staff"],
  "routes/api.v1.teams.practices.status.ts": ["schedule.staff"],
  "routes/api.v1.teams.tournaments.ts": ["schedule.staff"],
  "routes/api.v1.teams.tournaments.tournament.ts": ["schedule.staff"],
  "routes/api.v1.teams.event.ts": ["schedule.event", "schedule.jobs"],
  "routes/api.v1.teams.event.rsvps.ts": ["schedule.event", "schedule.rsvp"],
  "routes/api.v1.teams.event.remind.ts": ["schedule.event"],
  "routes/api.v1.teams.event.jobs.ts": ["schedule.jobs"],
  "routes/api.v1.teams.event.job.ts": ["schedule.jobs"],
  "routes/api.v1.teams.event.job.holders.ts": ["schedule.jobs"],
  "routes/api.v1.teams.event.job.holder.ts": ["schedule.jobs"],
  "routes/api.v1.teams.event.job.reminders.ts": ["schedule.jobs"],
  "routes/api.v1.conversations.messages.ts": ["messages.thread"],
  "routes/api.v1.conversations.message.ts": ["messages.thread"],
  "routes/api.v1.conversations.replies.ts": ["messages.reactions"],
  "routes/api.v1.conversations.reactions.ts": ["messages.reactions"],
  "routes/api.v1.conversations.ack.ts": ["announcements.got-it"],
  "routes/api.v1.conversations.read.ts": ["messages.thread"],
  "routes/api.v1.conversations.unread.ts": ["messages.thread"],
  "routes/api.v1.conversations.done.ts": ["announcements.tracker"],
  "routes/api.v1.conversations.message.email.ts": ["messages.staff"],
  "routes/api.v1.conversations.people.ts": ["messages.groups", "messages.channels"],
  "routes/api.v1.auth.link.ts": ["auth.email-link"],
  "routes/api.v1.invites.invite.ts": ["auth.join-invite"],
  "routes/api.v1.invites.accept.ts": ["auth.join-invite"],
  "routes/api.v1.not-found.ts": "plumbing: JSON 404",

  // Family app
  "routes/family.tsx": "layout",
  "routes/family._index.tsx": ["schedule.family", "schedule.rsvp", "schedule.jobs"],
  "routes/family.feed.tsx": ["feed.view", "feed.post"],
  "routes/family.feed.post.tsx": ["feed.view"],
  "routes/family.messages.tsx": ["messages.inbox"],
  "routes/family.messages.new.tsx": ["messages.groups"],
  "routes/family.messages.with.tsx": ["messages.thread"],
  "routes/family.messages.thread.tsx": ["messages.thread", "messages.reactions"],
  "routes/family.settings.tsx": ["account.settings", "roster.household", "account.delete"],
  "routes/family.todo.tsx": ["tasks.family"],
  "routes/family.money.tsx": ["finances.family"],

  // Coach app
  "routes/game-day.tsx": ["lineups.game-day"],
  "routes/dashboard.tsx": "layout",
  "routes/dashboard._index.tsx": "plumbing: redirects to the last team",
  "routes/dashboard.teams.tsx": ["account.teams"],
  "routes/dashboard.teams.new.tsx": ["account.teams"],
  "routes/dashboard.account.tsx": ["account.settings", "settings.staff", "account.delete"],
  "routes/team.tsx": "layout",
  "routes/team._index.tsx": ["schedule.overview"],
  "routes/team.roster.tsx": ["roster.players"],
  "routes/team.roster-new.tsx": ["roster.players"],
  "routes/team.roster.player.edit.tsx": ["roster.players"],
  "routes/team.player.remove.tsx": ["roster.players"],
  "routes/team.contacts.tsx": ["roster.players"],
  "routes/team.contacts.new.tsx": ["roster.players"],
  "routes/team.contacts.edit.tsx": ["roster.players"],
  "routes/team.games.tsx": ["schedule.staff"],
  "routes/team.games-new.tsx": ["schedule.staff"],
  "routes/team.games.edit.tsx": ["schedule.staff"],
  "routes/team.games.game.lineup.tsx": ["lineups.planner", "lineups.assistant", "lineups.share-link"],
  "routes/team.games.game.card.ts": ["lineups.game-card"],
  "routes/team.practices-new.tsx": ["schedule.staff"],
  "routes/team.practices.edit.tsx": ["schedule.staff"],
  "routes/team.tournaments-new.tsx": ["schedule.staff"],
  "routes/team.tournaments.edit.tsx": ["schedule.staff", "schedule.tournament-files"],
  "routes/team.rsvps.tsx": ["schedule.event", "schedule.jobs"],
  "routes/team.rsvps.remind.tsx": ["schedule.event"],
  "routes/team.jobs.tsx": ["schedule.jobs-by-family"],
  "routes/team.settings.tsx": ["settings.team", "settings.staff"],
  "routes/team.families.tsx": ["roster.families"],
  "routes/team.families.edit.tsx": ["roster.families"],
  "routes/api.v1.teams.reports.ts": ["messages.reports"],
  "routes/api.v1.teams.reports.report.ts": ["messages.reports"],
  "routes/api.v1.teams.players.ts": ["roster.players"],
  "routes/api.v1.teams.players.new.ts": ["roster.players"],
  "routes/api.v1.teams.players.photo.ts": ["roster.players"],
  "routes/api.v1.teams.players.player.ts": ["roster.players"],
  "routes/api.v1.teams.players.end-guest.ts": ["roster.players"],
  "routes/api.v1.teams.families.ts": ["roster.families"],
  "routes/api.v1.teams.families.invite.ts": ["roster.families"],
  "routes/api.v1.teams.families.role.ts": ["roster.families"],
  "routes/api.v1.teams.families.family.ts": ["roster.families"],
  "routes/api.v1.teams.families.household.ts": ["roster.families"],
  "routes/team.reports.tsx": ["messages.reports"],
  "routes/team.messages.tsx": "layout",
  "routes/team.messages._index.tsx": ["messages.inbox", "messages.staff", "messages.groups", "messages.email-sorting"],
  "routes/team.messages.channels-new.tsx": ["messages.channels"],
  "routes/team.messages.thread.tsx": ["messages.thread", "messages.staff", "messages.reactions", "messages.channels", "messages.email-sorting"],
  "routes/team.feed.tsx": ["feed.view", "feed.post"],
  "routes/team.feed.post.tsx": ["feed.view"],
  "routes/team.announcements.tsx": "layout",
  "routes/team.announcements._index.tsx": ["announcements.tracker"],
  "routes/team.announcements-new.tsx": ["announcements.compose"],
  "routes/team.announcements.detail.tsx": ["announcements.tracker"],
  "routes/team.tasks.tsx": ["tasks.staff"],
  "routes/team.tasks-new.tsx": ["tasks.staff"],
  "routes/team.tasks.remind.tsx": ["tasks.staff"],
  "routes/team.tasks.detail.tsx": ["tasks.staff"],
  "routes/team.tasks.edit.tsx": ["tasks.staff"],
  "routes/team.money.tsx": ["finances.overview", "finances.record-payment"],
  "routes/team.money.items-new.tsx": ["finances.expenses"],
  "routes/team.money.item.tsx": ["finances.expenses"],
  "routes/team.money.invoices.tsx": ["finances.invoices"],
  "routes/team.money.venmo.tsx": "plumbing: redirects to the payment account page",
  "routes/team.money.account.tsx": ["finances.payment-accounts"],
  "routes/team.money.member.tsx": ["finances.overview", "finances.record-payment"],
};

/** Route files named in app/routes.ts, read as text (importing it needs React Router) */
function routeFiles(): string[] {
  const source = readFileSync(join(APP, "routes.ts"), "utf8");
  const files = [...source.matchAll(/["']((?:routes|api)\/[^"']+\.tsx?)["']/g)].map((m) => m[1]);
  return [...new Set(files)];
}

test("every route in app/routes.ts is placed in the parity catalog", () => {
  const missing = routeFiles().filter((file) => !(file in ROUTES));
  assert.deepEqual(
    missing,
    [],
    "List each new route in ROUTES in app/utils/parity-guard.test.ts with the feature ids it serves. " +
      "If it's a new feature, add it to FEATURES in app/utils/features.ts first (web: \"live\", ios and android \"planned\", " +
      "or \"never\" with a note). If it isn't a feature (a layout, a redirect, plumbing), give the reason as a string instead.",
  );
});

test("ROUTES names only routes and catalog features that exist", () => {
  const files = new Set(routeFiles());
  assert.deepEqual(Object.keys(ROUTES).filter((file) => !files.has(file)), [], "remove routes that are gone from app/routes.ts");
  const ids = new Set(FEATURES.map((f) => f.id));
  const unknown = Object.entries(ROUTES).flatMap(([file, v]) => (Array.isArray(v) ? v.filter((id) => !ids.has(id)).map((id) => `${file}: ${id}`) : []));
  assert.deepEqual(unknown, [], "these ids aren't in FEATURES (app/utils/features.ts)");
});

test("every web feature in the catalog has a route serving it", () => {
  const served = new Set(Object.values(ROUTES).flatMap((v) => (Array.isArray(v) ? v : [])));
  const orphans = FEATURES.filter((f) => f.web !== "planned" && f.web !== "never" && !served.has(f.id)).map((f) => f.id);
  assert.deepEqual(orphans, [], "a live web feature no route serves: list it under its route in ROUTES, or fix its web status");
});

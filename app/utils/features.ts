// Feature parity across web, iOS and Android: one catalog of what BenchTalk
// does, and where each piece stands on each surface. Pure, unit tested
// (features.test.ts).
//
// - The apps ask /api/v1/config which features are on for their platform and
//   version, and show only those. A feature turns on in the app version given
//   as `since`, once its status is beta or live, so the server decides what an
//   app shows without a new release.
// - NATIVE_FEATURES_OFF (comma separated; `messages.groups` for every
//   platform, `ios:messages.groups` for one) switches a feature off without a
//   deploy of the app: the kill switch for a native feature that misbehaves.
// - `screens` are the ids from the UX flows artifact (coach-01-overview, ...),
//   so design, plan (docs/native-app.md) and code share one vocabulary.
//
// Ids are stable: an app version ships knowing them. Rename one only by
// adding the new id and keeping the old one until no supported app reads it.

import { compareVersions, isVersion, type Platform } from "./api-client.ts";

/**
 * live: in a store release. beta: on in app builds from `since`, before or just
 * after its first store release. building: being made, off. planned: will be
 * made. never: deliberately not on this surface (say why in `note`).
 */
export type Status = "live" | "beta" | "building" | "planned" | "never";

export type Area =
  | "account"
  | "schedule"
  | "lineups"
  | "roster"
  | "messages"
  | "announcements"
  | "tasks"
  | "finances"
  | "feed"
  | "settings";

export type Availability = {
  status: Status;
  /** First app version with it; required for beta and live on a native platform */
  since?: string;
  note?: string;
};

export type Feature = {
  id: string;
  name: string;
  area: Area;
  /** Who uses it: team staff (any role), families (and adult players), or both */
  who: "staff" | "family" | "both";
  /** Screen ids from the UX flows artifact */
  screens: string[];
  web: Status;
  ios: Availability;
  android: Availability;
  /**
   * The App Store and Google Play reject an app without it (account deletion,
   * report and block, terms, privacy links; see docs/store-requirements.md).
   * storeBlockers() lists the ones a platform doesn't have yet.
   */
  storeRequired?: true;
};

const planned: Availability = { status: "planned" };
const webOnly = (note: string): Availability => ({ status: "never", note });

export const FEATURES: readonly Feature[] = [
  // Account and getting in
  { id: "auth.password", name: "Sign in with a password (coaches)", area: "account", who: "staff", screens: ["entry-02-login"], web: "live", ios: { status: "beta", since: "0.1.0" }, android: { status: "beta", since: "0.1.0" } },
  { id: "auth.email-code", name: "Sign in with an emailed 6-digit code (families)", area: "account", who: "both", screens: ["entry-05-magic-link"], web: "live", ios: { status: "beta", since: "0.1.0" }, android: { status: "beta", since: "0.1.0" } },
  { id: "auth.email-link", name: "Sign in from the emailed link (asked for in the app, it opens the app)", area: "account", who: "both", screens: ["entry-05-magic-link"], web: "live", ios: { status: "beta", since: "0.10.0", note: "Links asked for in the app open it (/app/sign-in/*); the web's own links open the browser" }, android: planned },
  { id: "auth.signup", name: "Coach sign-up and first team", area: "account", who: "staff", screens: ["entry-03-signup"], web: "live", ios: planned, android: planned },
  { id: "auth.join-invite", name: "Join from a family invite (opens the app from the email)", area: "account", who: "family", screens: ["entry-04-join-invite"], web: "live", ios: { status: "beta", since: "0.10.0", note: "Universal Links claim /join/* (and /app/sign-in/*, auth.email-link); pay, Got it and to-do links still open the web" }, android: planned },
  { id: "account.sides", name: "Switch between coach and family", area: "account", who: "both", screens: [], web: "live", ios: { status: "beta", since: "0.2.0" }, android: { status: "beta", since: "0.4.0" } },
  { id: "account.teams", name: "Switch teams", area: "account", who: "staff", screens: [], web: "live", ios: { status: "beta", since: "0.14.0" }, android: { status: "beta", since: "0.4.0" } },
  { id: "account.settings", name: "Account settings: name, notifications, calendar", area: "account", who: "both", screens: ["coach-20-account", "family-09-settings"], web: "live", ios: { status: "beta", since: "0.4.0" }, android: { status: "beta", since: "0.2.0" } },
  { id: "account.delete", name: "Delete my account", area: "account", who: "both", screens: [], web: "live", ios: { status: "beta", since: "0.4.0" }, android: { status: "beta", since: "0.2.0" }, storeRequired: true },
  { id: "account.legal", name: "Privacy policy, terms and support links", area: "account", who: "both", screens: [], web: "live", ios: { status: "beta", since: "0.1.0", note: "The account menu has opened them since 0.1.0; the pages went up on the web in December 2026" }, android: { status: "beta", since: "0.1.0", note: "In the menu, top right" }, storeRequired: true },
  { id: "account.terms", name: "Agree to the terms before posting", area: "account", who: "both", screens: [], web: "planned", ios: { status: "beta", since: "0.3.0" }, android: { status: "beta", since: "0.2.0" }, storeRequired: true },
  { id: "account.push", name: "Push notifications", area: "account", who: "both", screens: [], web: "live", ios: { status: "beta", since: "0.9.0", note: "Tapping a coach notification opens the web until the coach side is built" }, android: { status: "beta", since: "0.2.0", note: "Family pushes open in the app; coach ones open Home or the event page from 0.4.0, the rest on the web" } },
  { id: "account.tours", name: "Guided tours and Help", area: "account", who: "staff", screens: [], web: "live", ios: webOnly("Native screens teach in place instead"), android: webOnly("Native screens teach in place instead") },

  // Schedule, RSVPs, jobs
  { id: "schedule.overview", name: "Team overview: next game, two weeks ahead, Needs you", area: "schedule", who: "staff", screens: ["coach-01-overview"], web: "live", ios: { status: "beta", since: "0.14.0", note: "Needs you rows open on the web until their screens are in the app" }, android: { status: "beta", since: "0.4.0", note: "Needs you rows and the roster open on the web until their screens are in the app" } },
  { id: "schedule.staff", name: "Schedule: add and edit games, practices, tournaments", area: "schedule", who: "staff", screens: ["coach-02-schedule", "coach-06-tournament"], web: "live", ios: { status: "beta", since: "0.19.0", note: "Tournament files stay on the web (schedule.tournament-files); the lineup opens in the app from 0.25.0 (lineups.planner)" }, android: planned },
  { id: "schedule.family", name: "Family schedule with arrive-by times and changes marked", area: "schedule", who: "family", screens: ["family-01-schedule"], web: "live", ios: { status: "beta", since: "0.2.0" }, android: { status: "beta", since: "0.2.0" } },
  { id: "schedule.rsvp", name: "RSVP per kid (Going, Maybe, Can't go)", area: "schedule", who: "both", screens: ["family-01-schedule", "coach-03-event"], web: "live", ios: { status: "beta", since: "0.2.0" }, android: { status: "beta", since: "0.2.0" } },
  { id: "schedule.event", name: "Event page: who's coming, remind the rest, answer for a family", area: "schedule", who: "staff", screens: ["coach-03-event"], web: "live", ios: { status: "beta", since: "0.15.0", note: "With the coach Schedule list; Send a test of the reminder email stays on the web" }, android: { status: "beta", since: "0.4.0", note: "With the coach Schedule list; editing the game or practice, tournaments and Send a test stay on the web" } },
  { id: "schedule.jobs", name: "Jobs on events: take a spot, assign, remind", area: "schedule", who: "both", screens: ["coach-03-event", "family-01-schedule"], web: "live", ios: { status: "beta", since: "0.2.0", note: "Families since 0.2.0; staff add, assign and remind since 0.15.0" }, android: { status: "beta", since: "0.2.0" } },
  { id: "schedule.jobs-by-family", name: "Jobs by family", area: "schedule", who: "staff", screens: ["coach-17-jobs"], web: "live", ios: planned, android: planned },
  { id: "schedule.tournament-files", name: "Tournament files (rules, maps)", area: "schedule", who: "staff", screens: ["coach-06-tournament"], web: "live", ios: planned, android: planned },
  { id: "schedule.calendar-feed", name: "Calendar feed link", area: "schedule", who: "both", screens: ["coach-20-account", "family-09-settings"], web: "live", ios: { status: "beta", since: "0.4.0" }, android: { status: "beta", since: "0.2.0" } },

  // Lineups
  { id: "lineups.planner", name: "Lineup planner, quarter by quarter", area: "lineups", who: "staff", screens: ["coach-04-lineup"], web: "live", ios: { status: "beta", since: "0.25.0", note: "Tap a position to put a player there, bench, absent or injured, formations, copy a quarter, what changes each quarter, Clear lineup. The AI assistant and Game day stay on the web" }, android: planned },
  { id: "lineups.game-day", name: "Game day sideline view", area: "lineups", who: "staff", screens: ["coach-05-game-day"], web: "live", ios: planned, android: planned },
  { id: "lineups.assistant", name: "AI assistant coach (text and voice)", area: "lineups", who: "staff", screens: ["coach-04-lineup"], web: "live", ios: planned, android: planned },
  { id: "lineups.game-card", name: "Printable game card (PDF)", area: "lineups", who: "staff", screens: [], web: "live", ios: webOnly("Printed from a computer, on the web (decided 2026-12-18)"), android: webOnly("Printed from a computer, on the web (decided 2026-12-18)") },
  { id: "lineups.share-link", name: "Public lineup share link", area: "lineups", who: "staff", screens: ["coach-04-lineup"], web: "live", ios: { status: "beta", since: "0.25.0" }, android: planned },

  // Roster and families
  { id: "roster.players", name: "Roster: add and edit players, photos", area: "roster", who: "staff", screens: ["coach-07-roster"], web: "live", ios: { status: "beta", since: "0.22.0", note: "Add, edit and remove players, photos, positions and guest time." }, android: planned },
  { id: "roster.import", name: "Import a roster from a CSV, PDF or photo", area: "roster", who: "staff", screens: ["coach-07-roster"], web: "live", ios: webOnly("Done once a season with a file on a computer; the app's Roster links to it on the web (decided 2026-12-18)"), android: webOnly("Done once a season with a file on a computer; the app's Roster links to it on the web (decided 2026-12-18)") },
  { id: "roster.families", name: "Families: invite, who's on the app, households and roles", area: "roster", who: "staff", screens: ["coach-08-families"], web: "live", ios: { status: "beta", since: "0.23.0", note: "Households with invites, invite links and team roles; a family's page with Message and Notes; Add and Edit family with guests, roles and Save and invite. An adult team's players are edited on the Roster" }, android: planned },
  { id: "roster.household", name: "Your family: add or remove another parent", area: "roster", who: "family", screens: ["family-09-settings"], web: "live", ios: { status: "beta", since: "0.11.0" }, android: { status: "beta", since: "0.3.0" } },

  // Messages
  { id: "messages.inbox", name: "Messages: team chat, channels, threads, unread", area: "messages", who: "both", screens: ["coach-09-messages", "family-06-messages"], web: "live", ios: { status: "beta", since: "0.3.0", note: "Family side; the staff side since 0.16.0 (messages.staff)" }, android: { status: "beta", since: "0.2.0" } },
  { id: "messages.thread", name: "Conversation: send, read receipts, Mark unread", area: "messages", who: "both", screens: ["coach-10-thread", "family-07-thread", "family-08-team-chat"], web: "live", ios: { status: "beta", since: "0.3.0", note: "Read receipts from 0.12.0; Mark unread (staff only, as on the web) from 0.16.0" }, android: { status: "beta", since: "0.2.0" } },
  { id: "messages.reactions", name: "Reactions and threaded replies", area: "messages", who: "both", screens: ["coach-10-thread", "family-07-thread"], web: "live", ios: { status: "beta", since: "0.3.0" }, android: { status: "beta", since: "0.2.0" } },
  { id: "messages.groups", name: "Group chats anyone can start", area: "messages", who: "both", screens: ["coach-09-messages", "family-06-messages"], web: "live", ios: { status: "beta", since: "0.13.0", note: "Family side; staff start them since 0.16.0 (messages.staff)" }, android: planned },
  { id: "messages.staff", name: "Staff Messages: their inbox, private threads with families, Send by email", area: "messages", who: "staff", screens: ["coach-09-messages", "coach-10-thread"], web: "live", ios: { status: "beta", since: "0.16.0", note: "The team chat, channels, private threads and groups, New message, the Email switch and Try again, Mark unread. Making and managing channels and sorting emails stay on the web" }, android: planned },
  { id: "messages.channels", name: "Channels (staff make and manage them)", area: "messages", who: "both", screens: ["coach-09-messages"], web: "live", ios: { status: "beta", since: "0.18.0", note: "Families read channels and Leave from 0.13.0; staff make, edit, archive and pick who's in them from 0.18.0" }, android: planned },
  { id: "messages.email-sorting", name: "Emails to sort, coach notes on a family", area: "messages", who: "staff", screens: ["coach-09-messages", "coach-10-thread"], web: "live", ios: { status: "beta", since: "0.20.0" }, android: planned },
  { id: "messages.report-block", name: "Report a message or post, block a person", area: "messages", who: "both", screens: [], web: "planned", ios: { status: "beta", since: "0.3.0", note: "Messages and people so far; posts and comments come with the feed" }, android: { status: "beta", since: "0.2.0", note: "Posts and comments since 0.3.0" }, storeRequired: true },
  { id: "messages.reports", name: "Staff review reports: remove or dismiss", area: "messages", who: "staff", screens: [], web: "live", ios: { status: "beta", since: "0.21.0", note: "The report push still opens the web until coach pushes open screens" }, android: planned },

  // Announcements
  { id: "announcements.compose", name: "New announcement", area: "announcements", who: "staff", screens: ["coach-11-announcement-new"], web: "live", ios: { status: "beta", since: "0.17.0" }, android: planned },
  { id: "announcements.tracker", name: "Announcement tracker", area: "announcements", who: "staff", screens: ["coach-12-announcement-tracker"], web: "live", ios: { status: "beta", since: "0.17.0", note: "Family notes from 0.20.0 (messages.email-sorting)" }, android: planned },
  { id: "announcements.got-it", name: "Got it on an announcement", area: "announcements", who: "family", screens: ["family-08-team-chat"], web: "live", ios: { status: "beta", since: "0.3.0" }, android: { status: "beta", since: "0.2.0" } },

  // Tasks
  { id: "tasks.staff", name: "Tasks: create, the families grid, confirm", area: "tasks", who: "staff", screens: ["coach-13-tasks"], web: "live", ios: { status: "beta", since: "0.26.0", note: "The tasks and a by-family view with tap to confirm and Message (the thread opens with their open tasks drafted); a task's page with filters, confirm and take back, notes, add and take off players; New, Edit and Delete; Remind with Send a test" }, android: planned },
  { id: "tasks.family", name: "To do: check tasks off", area: "tasks", who: "family", screens: ["family-02-todo"], web: "live", ios: { status: "beta", since: "0.5.0" }, android: { status: "beta", since: "0.3.0" } },

  // Finances
  { id: "finances.overview", name: "Finances: balance, payments to confirm, people", area: "finances", who: "staff", screens: ["coach-14-finances"], web: "live", ios: { status: "beta", since: "0.27.0", note: "The Finances tab: the four totals, Ready to invoice (the Invoices screen from 1.1.0, finances.invoices), expenses (each opens its page from 1.1.0, finances.expenses), People with each one's page (what each share comes to, history with Undo and Send receipt, their invoices with the pay link, Venmo note codes) and Recent activity; How families pay lists the accounts and sets them up on the web" }, android: planned },
  { id: "finances.expenses", name: "Expenses and shares", area: "finances", who: "staff", screens: ["coach-15-expense"], web: "live", ios: { status: "beta", since: "1.1.0", note: "New expense (split or each person's own amount, refundable, games, who shares it) and the expense's page: the figures, each person, History with Undo, Settle up and Reopen, Match the total, Who shares it with Match RSVPs, Pay out, Cover part of the cost, Refund received, Refund families, Games and Edit details. Receipts are listed and open, and uploading them stays on the web" }, android: planned },
  { id: "finances.invoices", name: "Invoices: send, edit the email, see what's paid", area: "finances", who: "staff", screens: ["coach-16-invoices"], web: "live", ios: { status: "beta", since: "1.1.0", note: "The Invoices screen from Ready to invoice: what's ready for each family with its lines, picking who gets it and Send; every sent invoice with its lines, status and Copy pay link; the invoice and receipt emails to edit with Insert and a preview. A person's page sends just their invoice and emails a sent one again" }, android: planned },
  { id: "finances.record-payment", name: "Record it: confirm Venmo and Zelle payments and claims", area: "finances", who: "staff", screens: ["coach-14-finances"], web: "live", ios: { status: "beta", since: "0.27.0", note: "Payments to confirm: Record it with who it's for, Confirm it arrived with the amount, method, day and receipt, and Dismiss; on a person's page Record a payment (siblings, paid by someone else, receipt) and Pay back" }, android: planned },
  { id: "finances.payment-accounts", name: "Payment accounts and Gmail forwarding setup", area: "finances", who: "staff", screens: [], web: "live", ios: webOnly("A one-time setup in Gmail on a computer; the app links to the web page"), android: webOnly("A one-time setup in Gmail on a computer; the app links to the web page") },
  { id: "finances.family", name: "Family finances: amount due, pay with Venmo or Zelle, I sent a payment", area: "finances", who: "family", screens: ["family-03-finances"], web: "live", ios: { status: "beta", since: "0.6.0" }, android: { status: "beta", since: "0.3.0" } },

  // Feed
  { id: "feed.view", name: "Feed: photos and videos, likes, comments", area: "feed", who: "both", screens: ["coach-18-feed", "family-04-feed", "family-05-post"], web: "live", ios: { status: "beta", since: "0.7.0" }, android: { status: "beta", since: "0.3.0" } },
  { id: "feed.post", name: "Post photos and videos", area: "feed", who: "both", screens: ["coach-18-feed", "family-04-feed"], web: "live", ios: { status: "beta", since: "0.8.0" }, android: { status: "beta", since: "0.3.0", note: "Videos that aren't H.264 (HEVC) are converted on the phone from 0.4.1" } },

  // Team settings
  { id: "settings.team", name: "Team settings: details, arrival times, kind", area: "settings", who: "staff", screens: ["coach-19-settings"], web: "live", ios: { status: "beta", since: "1.1.0", note: "Settings from the Team tab: the team's details, arrival times and kind (youth or adult, while it has no players)." }, android: planned },
  { id: "settings.staff", name: "Team staff: invite, roles, archive the team", area: "settings", who: "staff", screens: ["coach-19-settings", "coach-20-account"], web: "live", ios: { status: "beta", since: "1.1.0", note: "In a team's Settings: the staff with their roles, and for the owner Invite (with the link to share when it isn't emailed), pending invites to copy or revoke, change a role, remove someone, and Archive or Unarchive. Inviting to several teams at once is still on the web's Account page." }, android: planned },
];

const ON: ReadonlySet<Status> = new Set(["beta", "live"]);

/** Ids switched off by NATIVE_FEATURES_OFF for this platform */
export function parseFeaturesOff(value: string | null | undefined, platform: Platform): Set<string> {
  const off = new Set<string>();
  for (const raw of (value ?? "").split(",")) {
    const item = raw.trim();
    if (!item) continue;
    const [scope, id] = item.includes(":") ? item.split(":", 2) : [null, item];
    if (scope === null || scope === platform) off.add(id);
  }
  return off;
}

export function isOn(feature: Feature, platform: Platform, version: string, off: ReadonlySet<string> = new Set()): boolean {
  const a = feature[platform];
  if (!ON.has(a.status) || off.has(feature.id)) return false;
  return a.since !== undefined && compareVersions(version, a.since) >= 0;
}

/** Every feature id with whether it's on, for /api/v1/config */
export function featuresFor(platform: Platform, version: string, off: ReadonlySet<string> = new Set()): Record<string, boolean> {
  return Object.fromEntries(FEATURES.map((f) => [f.id, isOn(f, platform, version, off)]));
}

/** Problems with the catalog itself; the test fails on any */
export function catalogProblems(features: readonly Feature[] = FEATURES): string[] {
  const problems: string[] = [];
  const seen = new Set<string>();
  for (const f of features) {
    if (!/^[a-z]+\.[a-z-]+$/.test(f.id)) problems.push(`${f.id}: id must look like area.name`);
    if (!f.id.startsWith(`${f.area}.`) && !(f.area === "account" && f.id.startsWith("auth."))) problems.push(`${f.id}: id must start with its area`);
    if (seen.has(f.id)) problems.push(`${f.id}: duplicate id`);
    seen.add(f.id);
    for (const p of ["ios", "android"] as const) {
      const a = f[p];
      if (ON.has(a.status) && (!a.since || !isVersion(a.since))) problems.push(`${f.id}: ${p} is ${a.status} without a valid since`);
      if (a.status === "never" && !a.note) problems.push(`${f.id}: ${p} is never without a note saying why`);
    }
  }
  return problems;
}

/**
 * Features the stores require that this platform doesn't have in a build yet
 * (beta or live). Empty before a store submission, or the review fails.
 */
export function storeBlockers(platform: Platform, features: readonly Feature[] = FEATURES): string[] {
  return features.filter((f) => f.storeRequired && !ON.has(f[platform].status)).map((f) => f.id);
}

/** How many features each surface has at each status, for the plan's parity table */
export function paritySummary(features: readonly Feature[] = FEATURES) {
  const surfaces = ["web", "ios", "android"] as const;
  return Object.fromEntries(
    surfaces.map((s) => {
      const counts: Record<Status, number> = { live: 0, beta: 0, building: 0, planned: 0, never: 0 };
      for (const f of features) counts[s === "web" ? f.web : f[s].status]++;
      return [s, counts];
    })
  ) as Record<(typeof surfaces)[number], Record<Status, number>>;
}

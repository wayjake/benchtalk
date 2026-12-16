// What Announcements look like to the native apps' staff side
// (docs/api/v1/README.md, "Announcements"): the list, the compose form and
// the tracker. Pure and unit tested (announcement-json.test.ts).
//
// Built field by field, never by spreading the server's rows: a recipient row
// carries its Got it link's token and the email provider's id. The web's
// tracker works a few things out in its page (which filter a family is in,
// the state's wording); the apps get them worked out here instead. The two
// copies must agree: change team.announcements.detail.tsx with this file.
import { ASKS, MAX_BODY, MAX_SUBJECT, type Ask } from "./announcements.ts";

export type RecipientState = "failed" | "bounced" | "replied" | "acknowledged" | "opened" | "delivered" | "sent" | "pending";
type Tone = "danger" | "success" | "primary" | "neutral" | "warning";

// ---------------------------------------------------------------------------
// The list

export type AnnouncementRowInput = {
  id: string;
  subject: string;
  ask: Ask;
  createdAt: string;
  total: number;
  opened: number;
  replied: number;
  acknowledged: number;
  bounced: number;
  failed: number;
};

export const askLabel: Record<Ask, string> = { none: "Just sharing", ack: "Asked for “Got it”", reply: "Asked for a reply" };

export function announcementRowJson(a: AnnouncementRowInput) {
  // As the web list: what was asked for, done
  const responded = a.ask === "ack" ? a.acknowledged + a.replied : a.ask === "reply" ? a.replied : a.opened;
  return {
    id: a.id,
    subject: a.subject,
    ask: a.ask,
    askLabel: askLabel[a.ask],
    createdAt: a.createdAt,
    total: a.total,
    responded,
    respondedLabel: `${responded} of ${a.total} ${a.ask === "none" ? "opened" : "responded"}`,
    replied: a.replied,
    failed: a.failed,
    bounced: a.bounced,
  };
}

// ---------------------------------------------------------------------------
// The compose form

export type ComposeInput = {
  families: { email: string; label: string; onApp: boolean }[];
  from: string;
  hasOwnAddress: boolean;
  emailConfigured: boolean;
  /** Not production: every family's copy goes to this address (the sender's) */
  redirectedTo: string | null;
  words: { family: string; families: string };
};

export function composeJson(c: ComposeInput) {
  return {
    families: c.families.map((f) => ({ email: f.email, label: f.label, onApp: f.onApp })),
    from: c.from,
    hasOwnAddress: c.hasOwnAddress,
    emailConfigured: c.emailConfigured,
    redirectedTo: c.redirectedTo,
    words: { family: c.words.family, families: c.words.families },
    asks: ASKS.map((value) => ({ value, ...askOption(value, c.words.family) })),
    limits: { subject: MAX_SUBJECT, body: MAX_BODY },
  };
}

function askOption(ask: Ask, family: string) {
  if (ask === "ack") return { title: "A “Got it” tap", hint: "One button in the email. The surest way to know they read it" };
  if (ask === "reply") return { title: "A reply", hint: `Their answer lands in your messages, one thread per ${family}` };
  return { title: "Nothing", hint: "Just sharing information" };
}

/**
 * Where it goes, as the compose page says it: to every family is the team
 * chat (sendAnnouncement's rule), otherwise each family's private thread.
 */
export function audienceNote(picked: number, everyone: number, words: { family: string; families: string }) {
  if (picked === 0) return null;
  return picked === everyone
    ? `Going to every ${words.family}, so it's also posted in the team chat. Replies, by email too, show under it where everyone on the app can see them.`
    : `Each ${words.family} gets it privately, in their thread with you, and their replies stay private.`;
}

// ---------------------------------------------------------------------------
// The tracker

export type RecipientInput = {
  id: string;
  familyEmail: string;
  familyLabel: string;
  sentToEmail: string;
  conversationId: string | null;
  mine: boolean;
  inTeamChat: boolean;
  messageId: string | null;
  onApp: boolean;
  pushReady: boolean;
  state: RecipientState;
  needsYou: boolean;
  needsYouReason: string | null;
  needsReply: boolean;
  seenInApp: boolean;
  lastReply: string | null;
  error: string | null;
  bounceReason: string | null;
  sentAt: string | null;
  deliveredAt: string | null;
  openedAt: string | null;
  repliedAt: string | null;
  acknowledgedAt: string | null;
  acknowledgedBy: string | null;
  acknowledgedVia: "app" | "email" | null;
  remindedAt: string | null;
  bouncedAt: string | null;
};

export type TrackerInput = {
  announcement: { id: string; subject: string; body: string; ask: Ask; createdAt: string; sentBy: string };
  senderName: string;
  recipients: RecipientInput[];
  stats: {
    total: number;
    delivered: number;
    opened: number;
    emailOpens: number;
    replied: number;
    acknowledged: number;
    bounced: number;
    failed: number;
    needsYou: number;
    awaiting: number;
    responded: number;
  };
  shared: boolean;
  viewerId: string;
  words: { family: string; families: string };
};

const stateLabel: Record<RecipientState, string> = {
  failed: "Didn't send",
  bounced: "Bounced",
  replied: "Replied",
  acknowledged: "Got it",
  opened: "Opened",
  delivered: "Delivered",
  sent: "Sent",
  pending: "Sending",
};

const stateTone: Record<RecipientState, Tone> = {
  failed: "danger",
  bounced: "danger",
  replied: "success",
  acknowledged: "success",
  opened: "primary",
  delivered: "neutral",
  sent: "neutral",
  pending: "neutral",
};

// The web's StateBadge: an email open is only "probably" (Apple Mail opens
// everything, many clients block the pixel)
export function stateBadge(r: Pick<RecipientInput, "state" | "seenInApp">, opensTracked: boolean) {
  if (r.state === "opened") return { text: r.seenInApp ? "Seen in app" : "Probably opened", tone: "primary" as Tone };
  if ((r.state === "delivered" || r.state === "sent") && !opensTracked) return { text: stateLabel[r.state], tone: "neutral" as Tone };
  return { text: stateLabel[r.state], tone: stateTone[r.state] };
}

// Hasn't done what was asked (awaitingResponse in announcements.server.ts)
export function isQuiet(r: Pick<RecipientInput, "state" | "acknowledgedAt" | "repliedAt" | "openedAt" | "seenInApp">, ask: Ask) {
  if (r.state === "failed" || r.state === "bounced") return false;
  if (ask === "ack") return !r.acknowledgedAt && !r.repliedAt;
  if (ask === "reply") return !r.repliedAt;
  return !r.openedAt && !r.seenInApp && !r.repliedAt;
}

function timeline(r: RecipientInput) {
  const via = r.acknowledgedVia === "email" ? " (email link)" : r.acknowledgedVia === "app" ? " (in the app)" : "";
  const steps: { label: string; at: string | null; problem: boolean }[] = [
    { label: "Sent", at: r.sentAt, problem: false },
    { label: "Delivered", at: r.deliveredAt, problem: false },
    { label: r.seenInApp && !r.openedAt ? "Seen in app" : "Opened", at: r.openedAt, problem: false },
    { label: `Got it${r.acknowledgedBy ? ` from ${r.acknowledgedBy}` : ""}${via}`, at: r.acknowledgedAt, problem: false },
    { label: "Replied", at: r.repliedAt, problem: false },
    { label: "Bounced", at: r.bouncedAt, problem: true },
  ];
  return steps.filter((s): s is { label: string; at: string; problem: boolean } => s.at != null);
}

export function recipientJson(r: RecipientInput, ask: Ask, opensTracked: boolean) {
  return {
    id: r.id,
    label: r.familyLabel,
    email: r.familyEmail,
    // A test server sends each family's copy to the sender instead
    testCopyTo: r.sentToEmail !== r.familyEmail ? r.sentToEmail : null,
    onApp: r.onApp,
    pushReady: r.pushReady,
    state: r.state,
    badge: stateBadge(r, opensTracked),
    needsYou: r.needsYou,
    needsYouReason: r.needsYouReason,
    needsReply: r.needsReply,
    quiet: isQuiet(r, ask),
    replied: Boolean(r.repliedAt),
    acknowledged: Boolean(r.acknowledgedAt),
    lastReply: r.lastReply,
    error: r.error,
    bounceReason: r.bounceReason,
    sentAt: r.sentAt,
    remindedAt: r.remindedAt,
    acknowledgedAt: r.acknowledgedAt,
    acknowledgedBy: r.acknowledgedBy,
    timeline: timeline(r),
    // Where it is in the app: your private thread with them, or the team chat
    // copy (replies in the thread under it). The tracker leaves it out of
    // someone else's private copy.
    conversationId: r.mine || r.inTeamChat ? r.conversationId : null,
    messageId: r.inTeamChat ? r.messageId : null,
    mine: r.mine,
    inTeamChat: r.inTeamChat,
  };
}

export function trackerJson(t: TrackerInput) {
  const { announcement: a, stats, words } = t;
  const opensTracked = stats.emailOpens > 0;
  const sender = a.sentBy === t.viewerId;
  const recipients = t.recipients.map((r) => recipientJson(r, a.ask, opensTracked));
  const quiet = recipients.filter((r) => r.quiet).length;
  const quietLabel = a.ask === "none" ? (opensTracked ? "Not opened" : "No response") : "Waiting";
  const filters = [
    { value: "needs", label: "Needs you", count: stats.needsYou },
    { value: "quiet", label: quietLabel, count: quiet },
    { value: "replied", label: "Replied", count: stats.replied },
    ...(a.ask === "ack" ? [{ value: "ack", label: "Got it", count: stats.acknowledged }] : []),
    { value: "all", label: "All", count: stats.total },
  ];
  const plural = (n: number) => (n === 1 ? words.family : words.families);
  return {
    announcement: { id: a.id, subject: a.subject, body: a.body, ask: a.ask, askLabel: askLabel[a.ask], createdAt: a.createdAt },
    senderName: t.senderName,
    sentByMe: sender,
    shared: t.shared,
    words: { family: words.family, families: words.families },
    summary: {
      responded: stats.responded,
      total: stats.total,
      percent: stats.total ? Math.round((stats.responded / stats.total) * 100) : 0,
      label: a.ask === "ack" ? "responded (Got it or a reply)" : a.ask === "reply" ? "replied" : "opened or replied",
      delivered: stats.delivered,
      opened: opensTracked || stats.opened ? stats.opened : null,
      replied: stats.replied,
      acknowledged: a.ask === "ack" ? stats.acknowledged : null,
      failed: stats.failed,
      bounced: stats.bounced,
      note:
        !opensTracked && stats.total > 0
          ? "No email opens reported yet. Opens only show if open tracking is on for the sending domain, and even then they're approximate. Replies and “Got it” taps are exact."
          : null,
    },
    filters,
    defaultFilter: stats.needsYou > 0 ? "needs" : "all",
    recipients,
    // It goes out from the sender's address and replies land in their threads, so only they send it again or remind
    retry: sender && stats.failed > 0 ? { count: stats.failed, label: `Send again to ${stats.failed} ${stats.failed === 1 ? `${words.family} whose email didn't send` : `${words.families} whose email didn't send`}` } : null,
    remind: sender && stats.awaiting > 0 ? { count: stats.awaiting, label: `Remind ${stats.awaiting} ${stats.awaiting === 1 ? `${words.family} who hasn't` : `${words.families} who haven't`} responded` } : null,
    // Someone else's, sent privately: what families write back is theirs to see
    othersNote: sender || t.shared ? null : `What each ${words.family} writes back goes to ${t.senderName}'s private messages with them, so only ${t.senderName} sees it.`,
    familiesLabel: `${stats.total} ${plural(stats.total)}`,
  };
}

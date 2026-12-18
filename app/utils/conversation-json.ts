// What a conversation and its messages look like to the native apps
// (docs/api/v1/README.md, "Messages"), and the words and send rules the web
// family thread shares with them. Pure and unit tested (conversation-json.test.ts).
//
// The JSON is built field by field, never by spreading the server's own
// types: those carry things a family must not see (a coach's failed email,
// the whole inbound email, Needs reply) and web-only links.
import { OBJECTIONABLE_MESSAGE, isObjectionable } from "./moderation.ts";

export type ConversationKind = "team" | "direct" | "group" | "channel";
export type StaffRoleName = "coach" | "assistant-coach" | "team-manager";

// ---------------------------------------------------------------------------
// Words at the top of a thread, in its box and when it's empty

export type ThreadWordsInput = {
  kind: ConversationKind;
  teamName: string;
  /** An adult team: "every player and coach" */
  adult: boolean;
  /** A private thread: the person on the other side */
  other: { name: string; firstName: string } | null;
  group: { title: string; subtitle: string } | null;
  channel: { name: string; topic: string | null; summary: string } | null;
  canPost: boolean;
  canReply: boolean;
  /**
   * A private thread seen by its staff member: whose family it is ("Ava &
   * Ruby", or "Player" on an adult team) and whether they're on the app or
   * only reachable by email. Null on the family side.
   */
  staffView?: { kids: string; onApp: boolean; family: string } | null;
};

export type ThreadWords = {
  title: string;
  subtitle: string;
  emptyText: string;
  placeholder: string;
  /** Why nothing can be sent here (the staff member left, the channel is archived), or null */
  readOnly: string | null;
  /** Families can reply in threads but not start messages ("Only staff post"), or null */
  postNote: string | null;
};

export function threadWords(c: ThreadWordsInput): ThreadWords {
  const { kind, teamName, other, group, channel } = c;
  const direct = kind === "direct" ? other ?? { name: c.staffView ? "Family" : "Coach", firstName: c.staffView ? "Family" : "Coach" } : null;
  // The staff side of a private thread, in the web coach thread's words
  if (direct && c.staffView) {
    const { kids, onApp, family } = c.staffView;
    return {
      title: direct.name,
      subtitle: `${kids} · ${onApp ? `private: only you and this ${family}` : "by email, not on the app yet · only you see this"}`,
      emptyText: onApp
        ? `Only you and ${direct.firstName} see what's written here.`
        : `${direct.firstName} isn't on the app yet: what you send here reaches them by email when you tick Email.`,
      placeholder: `Message ${direct.firstName}`,
      readOnly: null,
      postNote: null,
    };
  }
  const title = group ? group.title : channel ? `# ${channel.name}` : direct ? direct.name : "Team chat";
  const subtitle = group
    ? `${teamName} · ${group.subtitle} · only they can see it`
    : channel
      ? `${teamName} · ${channel.topic ?? channel.summary}`
      : direct
        ? `${teamName} · private: only you and ${direct.firstName}`
        : `${teamName} · ${c.adult ? "every player and coach" : "every family and coach"} can see this`;
  const emptyText = group
    ? "No messages yet. Only the people in this group see what's written here."
    : channel
      ? `No messages yet in #${channel.name}.`
      : direct
        ? `Questions about practice, playing time, anything? Only ${direct.firstName} sees what you write here.`
        : "No messages yet. Say hi to the team.";
  const placeholder = group ? "Message the group" : channel ? `Message #${channel.name}` : direct ? `Message ${direct.firstName}` : "Message the team";
  const readOnly = c.canReply
    ? null
    : channel
      ? "This channel is archived."
      : `${direct?.firstName ?? "They"} is no longer on the team staff, so you can't send messages here.`;
  const postNote = c.canPost ? null : "Only staff post here. You can react and reply in a thread.";
  return { title, subtitle, emptyText, placeholder, readOnly, postNote };
}

/**
 * Why a message can't be sent, or null when it can. Same order as the web
 * thread: a read-only thread, then "only staff post" (replies in a thread
 * are still allowed), then words BenchTalk doesn't allow.
 */
export function sendRefusal(c: { kind: ConversationKind; canPost: boolean; canReply: boolean; replyTo: string | null; body: string }) {
  if (!c.canReply) return c.kind === "channel" ? "This channel is archived" : "They're no longer on the team staff";
  if (!c.replyTo && !c.canPost) return "Only staff post in this channel";
  if (isObjectionable(c.body)) return OBJECTIONABLE_MESSAGE;
  return null;
}

// ---------------------------------------------------------------------------
// The Messages list

export type ConversationRowInput = {
  id: string;
  kind: ConversationKind;
  teamId: string;
  teamName: string;
  title: string;
  subtitle: string;
  audience?: string | null;
  lastMessageAt: string | null;
  lastMessagePreview: string | null;
  unread: number;
  staffRole?: StaffRoleName | null;
  /** A staff member they haven't written to yet: no thread until it's opened */
  staffUserId?: string | null;
  /** Staff lists: the family isn't on the app, so it's email only */
  emailOnly?: boolean;
};

export function conversationRowJson(c: ConversationRowInput) {
  const unstarted = !c.id;
  return {
    id: unstarted ? null : c.id,
    kind: c.kind,
    teamId: c.teamId,
    teamName: c.teamName,
    title: c.title,
    subtitle: c.subtitle,
    staffRole: c.staffRole ?? null,
    audience: c.kind === "channel" ? c.audience ?? null : null,
    lastMessageAt: c.lastMessageAt,
    lastMessagePreview: c.lastMessagePreview,
    unread: c.unread,
    emailOnly: c.emailOnly ?? false,
    start: unstarted && c.staffUserId ? { teamId: c.teamId, staffId: c.staffUserId } : null,
  };
}

// ---------------------------------------------------------------------------
// One conversation and its messages

export type ConversationHeaderInput = ThreadWordsInput & {
  id: string;
  teamId: string;
  /** A private thread: the staff member's role, shown as a badge */
  staffRole: StaffRoleName | null;
  /** Reactions people can pick (utils/reactions.ts) */
  reactions: readonly string[];
  /** Who's looking: the conversation's staff side or its family side */
  side?: "staff" | "parent";
  /**
   * Staff in a private thread: where an email copy of a message goes, whether
   * the family would see it anyway (on the app with notifications on), and
   * whether email can be sent at all. Null for everyone else.
   */
  delivery?: { email: string | null; pushReady: boolean; emailConfigured: boolean } | null;
  /**
   * Staff in a private thread: the email the family's coach notes are kept
   * under (GET /teams/:teamId/family-notes?family=), and how many there are.
   * Null for everyone else.
   */
  family?: { email: string; notes: number } | null;
};

export function conversationJson(c: ConversationHeaderInput) {
  return {
    id: c.id,
    kind: c.kind,
    teamId: c.teamId,
    teamName: c.teamName,
    ...threadWords(c),
    staffRole: c.kind === "direct" ? c.staffRole : null,
    canPost: c.canPost,
    canReply: c.canReply,
    reactions: [...c.reactions],
    side: c.side ?? "parent",
    delivery: c.kind === "direct" && c.side === "staff" && c.delivery ? { ...c.delivery } : null,
    family: c.kind === "direct" && c.side === "staff" && c.family ? { email: c.family.email, notes: c.family.notes } : null,
  };
}

/** The parts of a server ThreadMessage (messages.server.ts) the apps get */
export type MessageInput = {
  id: string;
  senderId: string | null;
  senderName: string;
  senderRole: StaffRoleName | null;
  body: string;
  createdAt: string;
  viaEmail: boolean;
  /** A coach message that was also emailed, and where */
  emailedTo?: string | null;
  /** A coach message whose email didn't go out: why */
  emailError?: string | null;
  clientId: string | null;
  announcement: { id: string; subject: string; ask: "none" | "ack" | "reply" } | null;
  eventNotice: unknown;
  taskNotice: unknown;
  parentId: string | null;
  deleted: boolean;
  reactions: { emoji: string; count: number; mine: boolean; names: string[] }[];
  thread: { count: number; lastAt: string; names: string[] } | null;
};

export type MessageContext = {
  viewerId: string;
  kind: ConversationKind;
  /** Announcement copies this person has answered Got it to */
  acknowledged: ReadonlySet<string>;
};

export function messageJson(m: MessageInput, ctx: MessageContext) {
  const mine = m.senderId != null && m.senderId === ctx.viewerId;
  return {
    id: m.id,
    parentId: m.parentId,
    clientId: m.clientId,
    sender: { id: m.senderId, name: m.senderName, role: m.senderRole },
    mine,
    body: m.deleted ? "" : m.body,
    createdAt: m.createdAt,
    deleted: m.deleted,
    viaEmail: m.viaEmail,
    // Your own message's email copy (a coach's "Email" tick), so a failed one
    // can be sent again. Never anyone else's: it names the family's address.
    email: mine && !m.deleted && (m.emailedTo || m.emailError)
      ? { sentTo: m.emailedTo ?? null, error: m.emailedTo ? null : m.emailError ?? null }
      : null,
    announcement: m.announcement && !m.deleted
      ? { id: m.announcement.id, subject: m.announcement.subject, ask: m.announcement.ask, acknowledged: ctx.acknowledged.has(m.id) }
      : null,
    eventNotice: m.deleted ? null : m.eventNotice ?? null,
    taskNotice: m.deleted ? null : m.taskNotice ?? null,
    reactions: m.deleted ? [] : m.reactions.map((r) => ({ emoji: r.emoji, count: r.count, mine: r.mine, names: [...r.names] })),
    thread: m.thread ? { count: m.thread.count, lastAt: m.thread.lastAt, names: [...m.thread.names] } : null,
    // Your own message in a private thread, sent from the app (not an announcement or an email)
    canDelete: mine && !m.deleted && ctx.kind === "direct" && !m.viaEmail && m.announcement == null,
    // Anyone else's message can be reported, and its sender blocked when they have an account
    canReport: !mine && !m.deleted,
  };
}

/** The read-receipt summary (read-receipts.server.ts) the apps get with each page of messages */
export type ReceiptsInput = {
  kind: ConversationKind;
  participants: number;
  readers: { userId: string; name: string; upTo: string; marks: [upTo: string, at: string][] }[];
};

// One summary per conversation, as the web gets it; the app works out each
// message's readers (anyone but the sender whose upTo is at or past it, read
// at the first mark that reached it). Marks become objects rather than tuples.
export function receiptsJson(r: ReceiptsInput) {
  return {
    kind: r.kind,
    participants: r.participants,
    readers: r.readers.map((reader) => ({
      userId: reader.userId,
      name: reader.name,
      upTo: reader.upTo,
      marks: reader.marks.map(([upTo, at]) => ({ upTo, at })),
    })),
  };
}

// ---------------------------------------------------------------------------
// Group chats and channels (messages.groups): the New message picker, and who's
// in a group or channel. Never an email: families are keyed by an opaque hash
// (groups.server.ts), and members by their member row.

export type PickerOptionInput = {
  key: string;
  kind: "staff" | "family";
  name: string;
  detail: string;
  role: StaffRoleName | null;
  onApp: boolean;
  player?: boolean;
};

export function pickerOptionJson(o: PickerOptionInput) {
  return { key: o.key, kind: o.kind, name: o.name, detail: o.detail, role: o.role, onApp: o.onApp, player: o.player ?? false };
}

export type MemberInput = { id: string; userId: string | null; name: string; detail: string; role: StaffRoleName | null; pending: boolean };

function memberJson(m: MemberInput, viewerId: string, managerId: string | null) {
  return {
    id: m.id,
    userId: m.userId,
    name: m.name,
    detail: m.detail,
    role: m.role,
    pending: m.pending,
    you: m.userId != null && m.userId === viewerId,
    organizer: m.userId != null && m.userId === managerId,
  };
}

export type GroupAboutInput = {
  name: string | null;
  members: MemberInput[];
  managerId: string | null;
  canManage: boolean;
  addable: PickerOptionInput[];
};

/** A group chat's people panel. Only its organizer renames it and adds or removes people; anyone can leave. */
export function groupAboutJson(g: GroupAboutInput, viewerId: string) {
  return {
    kind: "group" as const,
    name: g.name,
    members: g.members.map((m) => memberJson(m, viewerId, g.managerId)),
    canManage: g.canManage,
    canLeave: true,
    addable: g.canManage ? g.addable.map(pickerOptionJson) : [],
  };
}

export type ChannelAudienceName = "everyone" | "staff" | "families" | "private";

export type ChannelAboutInput = {
  name: string;
  topic: string | null;
  audience?: ChannelAudienceName;
  audienceLabel?: string;
  summary: string;
  staffOnlyPosts: boolean;
  archived: boolean;
  members: MemberInput[];
  canLeave: boolean;
  /** Staff: rename it, change who's in it, archive it */
  canManage?: boolean;
  addable?: PickerOptionInput[];
};

/**
 * A channel's panel: what it's for and who's in it. Staff also get what they
 * need to manage it (its audience, who could be added); a family gets none of
 * that.
 */
export function channelAboutJson(c: ChannelAboutInput, viewerId: string) {
  const manage = Boolean(c.canManage);
  return {
    kind: "channel" as const,
    name: c.name,
    topic: c.topic,
    summary: c.summary,
    staffOnlyPosts: c.staffOnlyPosts,
    archived: c.archived,
    members: c.members.map((m) => memberJson(m, viewerId, null)),
    canLeave: c.canLeave,
    canManage: manage,
    audience: manage ? (c.audience ?? null) : null,
    audienceLabel: manage ? (c.audienceLabel ?? null) : null,
    addable: manage && !c.archived ? (c.addable ?? []).map(pickerOptionJson) : [],
  };
}

/** The four kinds of channel, in the words of the web's form */
export function channelAudiencesJson(options: Record<ChannelAudienceName, { label: string; detail: string }>) {
  return (["everyone", "staff", "families", "private"] as const).map((value) => ({
    value,
    label: options[value].label,
    detail: options[value].detail,
    // Families or private: pick who's in it
    picks: value === "families" || value === "private",
    // A 'families' channel picks families only: all staff are in it anyway
    familiesOnly: value === "families",
  }));
}

import { db, teams, users, type Conversation } from "~/db";
import { eq } from "drizzle-orm";
import { apiError } from "~/utils/api.server";
import {
  familyDelivery,
  familyLabels,
  getConversationAccess,
  getOrCreateDirectConversation,
  isGuardianOnTeam,
  groupSubtitle,
  groupTitle,
  loadGroupMembers,
  type ConversationAccess,
  type ThreadMessage,
} from "~/utils/messages.server";
import { channelView } from "~/utils/channels.server";
import { getStaffRoles } from "~/utils/team-access.server";
import { getCoachUserIds } from "~/utils/family.server";
import { blockedEitherWay } from "~/utils/moderation.server";
import { acknowledgedMessageIds, listFamilyNotes } from "~/utils/announcements.server";
import { REACTIONS } from "~/utils/reactions";
import { conversationJson, messageJson, type ThreadWordsInput } from "~/utils/conversation-json";
import { parseId } from "~/utils/ids";
import { isEmailConfigured } from "~/utils/email.server";
import { teamWords, teamKindOf } from "~/utils/team-words";

// The Messages endpoints of the native apps' API (docs/api/v1/README.md,
// "Messages"). Access is the web's (getConversationAccess); the JSON shape is
// conversation-json.ts. Both sides can open a conversation here: a parent who
// also coaches the team sees its team chat as staff, and the web would have
// sent them to the dashboard instead.

/** The conversation in the URL if this person can read it, else a 404 thrown */
export async function requireConversation(userId: string, idParam: string | undefined): Promise<ConversationAccess> {
  const found = await getConversationAccess(parseId(idParam), userId);
  if (!found) throw apiError(404, "not_found", "That conversation isn't there, or you're not in it.");
  return found;
}

const firstName = (name: string) => name.split(" ")[0];
const nameOf = (u: { name: string | null; email: string } | undefined) => u?.name || u?.email.split("@")[0] || null;

/** The words and switches at the top of a thread, as threadWords needs them */
export async function threadWordsInput(found: ConversationAccess, userId: string): Promise<ThreadWordsInput & { staffRole: ReturnType<typeof roleOf> }> {
  const { conversation, viewer } = found;
  const [team] = await db.select({ name: teams.name, kind: teams.kind }).from(teams).where(eq(teams.id, conversation.teamId)).limit(1);

  let other: ThreadWordsInput["other"] = null;
  let staffRole: ReturnType<typeof roleOf> = null;
  let staffView: ThreadWordsInput["staffView"] = null;
  if (conversation.kind === "direct" && viewer === "coach") {
    // The family, named as the web coach thread names it: the parent on the
    // app, else the names on the contacts for the thread's email
    const [parent] = conversation.parentUserId
      ? await db.select({ name: users.name, email: users.email }).from(users).where(eq(users.id, conversation.parentUserId)).limit(1)
      : [];
    const familyEmail = conversation.familyEmail ?? parent?.email.toLowerCase() ?? null;
    const label = familyEmail ? (await familyLabels(conversation.teamId, [familyEmail])).get(familyEmail) : undefined;
    const w = teamWords(teamKindOf(team?.kind));
    const name = parent?.name || label?.names[0] || (w.kind === "adult" ? label?.kids[0] : undefined) || parent?.email || familyEmail || w.Family;
    other = { name, firstName: firstName(name) };
    staffView = {
      kids: w.kind === "adult" ? "Player" : (label?.kids ?? []).join(" & ") || w.Family,
      // As the web: on the app while that parent is still linked to a kid on the team
      onApp: conversation.parentUserId ? await isGuardianOnTeam(conversation.parentUserId, conversation.teamId) : false,
      family: w.family,
    };
  } else if (conversation.kind === "direct") {
    // The person on the other side: the staff member for a parent, the parent for staff
    const otherId = viewer === "parent" ? conversation.staffUserId : conversation.parentUserId;
    const [person] = otherId ? await db.select({ name: users.name, email: users.email }).from(users).where(eq(users.id, otherId)).limit(1) : [];
    const name = nameOf(person) ?? (viewer === "parent" ? "Coach" : "Family");
    other = { name, firstName: firstName(name) };
    if (conversation.staffUserId) staffRole = roleOf((await getStaffRoles(conversation.teamId)).get(conversation.staffUserId));
  }

  let group: ThreadWordsInput["group"] = null;
  if (conversation.kind === "group") {
    const members = (await loadGroupMembers(conversation.teamId, [conversation.id])).get(conversation.id) ?? [];
    group = { title: groupTitle(conversation.name, members, userId), subtitle: groupSubtitle(members) };
  }

  let channel: ThreadWordsInput["channel"] = null;
  if (conversation.kind === "channel") {
    const info = await channelView(conversation, { id: userId, side: viewer });
    channel = { name: info.name, topic: info.topic, summary: info.summary };
  }

  return {
    kind: conversation.kind as ThreadWordsInput["kind"],
    teamName: team?.name ?? "Team",
    adult: team?.kind === "adult",
    other,
    group,
    channel,
    canPost: found.canPost,
    canReply: found.canReply,
    staffRole,
    staffView,
  };
}

function roleOf(role: string | null | undefined) {
  return role === "coach" || role === "assistant-coach" || role === "team-manager" ? role : null;
}

/**
 * Where a private thread's family notes are kept, as the web's thread page:
 * the thread's family email, or else its parent's account email.
 */
async function familyNotesKey(conversation: Conversation) {
  let email = conversation.familyEmail?.toLowerCase() ?? null;
  if (!email && conversation.parentUserId) {
    const [parent] = await db.select({ email: users.email }).from(users).where(eq(users.id, conversation.parentUserId)).limit(1);
    email = parent?.email.toLowerCase() ?? null;
  }
  if (!email) return null;
  return { email, notes: (await listFamilyNotes(conversation.teamId, email)).length };
}

/** The conversation object every thread response starts with */
export async function conversationHeader(found: ConversationAccess, userId: string) {
  const input = await threadWordsInput(found, userId);
  const staff = found.viewer === "coach";
  // The staff member's choice to email a message: where it goes, and whether the family would see it anyway
  const delivery = staff && found.conversation.kind === "direct"
    ? { ...(await familyDelivery(found.conversation)), emailConfigured: isEmailConfigured() }
    : null;
  return conversationJson({
    ...input,
    id: found.conversation.id,
    teamId: found.conversation.teamId,
    reactions: REACTIONS,
    side: staff ? "staff" : "parent",
    delivery,
    family: staff && found.conversation.kind === "direct" ? await familyNotesKey(found.conversation) : null,
  });
}

/** Turns server messages into the apps' JSON, with this person's Got it answers */
export async function messagesFor(conversation: Conversation, userId: string, list: ThreadMessage[]) {
  const acknowledged = new Set(await acknowledgedMessageIds(conversation, userId));
  return list.map((m) => messageJson(m, { viewerId: userId, kind: conversation.kind as ThreadWordsInput["kind"], acknowledged }));
}

/**
 * The family's private thread with one staff member, made the first time.
 * Only someone on that team's staff, on a team the family has kids on, and
 * never themselves (a parent who is also staff). Across a block (either way)
 * no new thread starts. Shared by /family/messages/with and the API.
 */
export async function openStaffThread(userId: string, familyTeamIds: string[], teamId: string | null, staffId: string | null) {
  if (!teamId || !staffId || !familyTeamIds.includes(teamId) || staffId === userId) return { error: "not_found" as const };
  if (!(await getCoachUserIds(teamId)).includes(staffId)) return { error: "not_found" as const };
  if (await blockedEitherWay(userId, staffId)) return { error: "blocked" as const };
  return { conversation: await getOrCreateDirectConversation(teamId, userId, staffId) };
}

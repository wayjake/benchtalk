import crypto from "node:crypto";
import { and, asc, eq, isNull, ne, or } from "drizzle-orm";
import {
  apiSessions,
  devicePushTokens,
  calendarFeeds,
  conversationMembers,
  conversationReadMarks,
  conversationReads,
  db,
  eventJobSignups,
  guardians,
  loginLinks,
  messageReactions,
  oauthTokens,
  passwordResets,
  postComments,
  postLikes,
  postUploads,
  posts,
  pushSubscriptions,
  teamMembers,
  teams,
  userBlocks,
  users,
} from "~/db";
import { hashPassword } from "~/utils/auth.server";
import { deletePost, discardUploads } from "~/utils/feed.server";
import { logEvent } from "~/utils/log.server";
import { clearPasswordFailures } from "~/utils/login-throttle.server";

// Deleting an account, as App Store guideline 5.1.1(v) and Google Play's
// account deletion policy require, from the apps (POST /api/v1/account/delete)
// and the web (account settings, and /delete-account for Google's web link).
//
// The users row can't go: messages, the ledger and dozens of other rows point
// at it, and the ledger is never edited. So the account is scrubbed in place
// and shows as "Deleted account" (decided 2026-12-07):
// - Gone: sign-in (email, password, devices, codes, reset links), push,
//   calendar link, connected accounts, blocks, staff roles and links to kids,
//   group memberships, reactions, read marks, their own job spots, and feed
//   posts with their photos and videos, comments, likes and drafts.
// - Kept: chat messages (others' threads still read right), finance records
//   (needed for the team's books), RSVPs and tasks they answered for a kid,
//   notes, announcements and invites they sent.
// - Teams they own pass to the longest-standing coach on the staff, or are
//   archived when there's no other staff, so families keep the history.
// Signing in again with the same email later makes a new, empty account.

export const DELETED_NAME = "Deleted account";

const STAFF_ORDER = ["coach", "owner", "assistant-coach", "team-manager"] as const;

/** What deleting would do to the teams they own, for the confirm screen */
export async function ownedTeamPlan(userId: string) {
  const owned = await db
    .select({ id: teams.id, name: teams.name, archivedAt: teams.archivedAt })
    .from(teams)
    .where(eq(teams.coachId, userId));
  return Promise.all(
    owned.map(async (t) => {
      const next = await successor(t.id, userId);
      return { teamId: t.id, name: t.name, nextOwner: next ? next.name : null, archived: Boolean(t.archivedAt) };
    })
  );
}

// The longest-standing staff member, coaches before assistant coaches before team managers
async function successor(teamId: string, leavingId: string) {
  const rows = await db
    .select({ userId: teamMembers.userId, role: teamMembers.role, id: teamMembers.id, name: users.name, email: users.email })
    .from(teamMembers)
    .innerJoin(users, eq(teamMembers.userId, users.id))
    .where(and(
      eq(teamMembers.teamId, teamId),
      eq(teamMembers.status, "active"),
      ne(teamMembers.userId, leavingId),
      isNull(users.deletedAt)
    ))
    .orderBy(asc(teamMembers.id));
  rows.sort((a, b) => STAFF_ORDER.indexOf(a.role) - STAFF_ORDER.indexOf(b.role));
  const next = rows[0];
  return next ? { userId: next.userId, name: next.name || next.email.split("@")[0] } : null;
}

export async function deleteAccount(userId: string) {
  const [user] = await db.select().from(users).where(eq(users.id, userId)).limit(1);
  if (!user || user.deletedAt) return false;
  const now = new Date().toISOString();

  // Teams they own
  const owned = await db.select({ id: teams.id, archivedAt: teams.archivedAt }).from(teams).where(eq(teams.coachId, userId));
  let handedOver = 0;
  let archived = 0;
  for (const team of owned) {
    const next = await successor(team.id, userId);
    if (next) {
      await db.update(teams).set({ coachId: next.userId, updatedAt: now }).where(eq(teams.id, team.id));
      handedOver++;
    } else if (!team.archivedAt) {
      await db.update(teams).set({ archivedAt: now, archivedBy: userId, updatedAt: now }).where(eq(teams.id, team.id));
      archived++;
    }
  }

  // The feed: posts with their files, then comments, likes and drafts
  const theirPosts = await db.select({ id: posts.id }).from(posts).where(eq(posts.authorId, userId));
  for (const post of theirPosts) await deletePost(post.id);
  const drafts = await db.select({ fileKey: postUploads.fileKey }).from(postUploads).where(eq(postUploads.userId, userId));
  await discardUploads(userId, drafts.map((d) => d.fileKey));

  await db.transaction(async (tx) => {
    await tx.delete(postComments).where(eq(postComments.userId, userId));
    await tx.delete(postLikes).where(eq(postLikes.userId, userId));
    await tx.delete(messageReactions).where(eq(messageReactions.userId, userId));
    await tx.delete(conversationReads).where(eq(conversationReads.userId, userId));
    await tx.delete(conversationReadMarks).where(eq(conversationReadMarks.userId, userId));
    await tx.delete(conversationMembers).where(eq(conversationMembers.userId, userId));
    await tx.delete(eventJobSignups).where(eq(eventJobSignups.userId, userId));
    await tx.delete(guardians).where(eq(guardians.userId, userId));
    await tx.update(teamMembers).set({ status: "removed", updatedAt: now }).where(eq(teamMembers.userId, userId));
    await tx.delete(pushSubscriptions).where(eq(pushSubscriptions.userId, userId));
    await tx.delete(calendarFeeds).where(eq(calendarFeeds.userId, userId));
    await tx.delete(oauthTokens).where(eq(oauthTokens.userId, userId));
    await tx.delete(passwordResets).where(eq(passwordResets.userId, userId));
    await tx.delete(loginLinks).where(eq(loginLinks.email, user.email));
    await tx.delete(devicePushTokens).where(eq(devicePushTokens.userId, userId));
    await tx.delete(apiSessions).where(eq(apiSessions.userId, userId));
    await tx.delete(userBlocks).where(or(eq(userBlocks.blockerId, userId), eq(userBlocks.blockedId, userId)));
    await tx
      .update(users)
      .set({
        email: `deleted-${userId}@deleted.invalid`,
        // Nobody knows this password, and the email above can't sign in anyway
        password: await hashPassword(crypto.randomBytes(32).toString("base64url")),
        name: DELETED_NAME,
        teamName: null,
        gameFormat: null,
        region: null,
        sendingEmail: null,
        toursSeen: null,
        notifyPrefs: null,
        termsAccepted: null,
        deletedAt: now,
        updatedAt: now,
      })
      .where(eq(users.id, userId));
  });
  await clearPasswordFailures(user.email);

  logEvent("account.deleted", { posts: theirPosts.length, teams_handed_over: handedOver, teams_archived: archived });
  return true;
}

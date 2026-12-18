// Emails to sort and coaches' notes on a family, as the native apps' staff
// side gets them (docs/api/v1/README.md, "Emails to sort and family notes").
// Pure and unit tested (sorting-json.test.ts).
//
// Built field by field, never by spreading the server's rows: an inbound email
// row carries the whole message, its headers and the provider's ids. The web's
// Messages index and FamilyNotes component use the same words; change them
// together.
import { stripQuotedReply } from "./email-reply.ts";
import { teamWords, type TeamKind } from "./team-words.ts";

/** How much of an email's text the list shows, as the web's card */
export const PREVIEW_MAX = 280;
/** The longest note addFamilyNote keeps */
export const NOTE_MAX = 2000;

export type UnmatchedInput = {
  id: string;
  fromEmail: string;
  fromName: string | null;
  subject: string | null;
  text: string | null;
  receivedAt: string;
  authPassed: boolean | null;
  isAutoReply: boolean;
};

/** One email waiting to be sorted: who sent it, the start of what they wrote, and whether to trust the sender */
export function unsortedEmailJson(u: UnmatchedInput) {
  return {
    id: u.id,
    from: u.fromName?.trim() || u.fromEmail,
    fromEmail: u.fromEmail,
    subject: u.subject?.trim() || null,
    preview: stripQuotedReply(u.text ?? "").body.slice(0, PREVIEW_MAX),
    receivedAt: u.receivedAt,
    /** False: the sender's address wasn't verified (SPF/DKIM/DMARC), so it could be anyone */
    verified: u.authPassed === true,
    autoReply: u.isAutoReply,
  };
}

export type FamilyChoice = { email: string; label: string };

/** GET /teams/:teamId/emails-to-sort: the emails, the families to move them to, and the screen's words */
export function emailsToSortJson(emails: UnmatchedInput[], families: FamilyChoice[], kind: TeamKind | null | undefined) {
  const w = teamWords(kind);
  return {
    emails: emails.map(unsortedEmailJson),
    families: [...families].sort((a, b) => a.label.localeCompare(b.label)).map((f) => ({ email: f.email, label: f.label })),
    words: {
      intro: `These came in by email but don't clearly belong to a ${w.family}, usually because they were sent from a different address. Choose the ${w.family} and they'll move into your thread with that ${w.family}.`,
      pick: `Which ${w.family}?`,
      empty: "Nothing to sort. Emails that don't clearly belong to anyone wait here.",
      noFamilies: `No ${w.family} emails yet. Add them on the roster first.`,
    },
  };
}

export type NoteInput = { id: string; body: string; createdAt: string; authorId: string; authorName: string };

export function familyNoteJson(n: NoteInput, viewerId: string) {
  return { id: n.id, body: n.body, createdAt: n.createdAt, authorName: n.authorName, mine: n.authorId === viewerId };
}

/** A family's notes, newest first, with the words the sheet needs. Only staff ever get these. */
export function familyNotesJson(family: string, notes: NoteInput[], viewerId: string, kind: TeamKind | null | undefined) {
  const w = teamWords(kind);
  return {
    family,
    notes: notes.map((n) => familyNoteJson(n, viewerId)),
    max: NOTE_MAX,
    words: {
      title: "Notes · coaches only",
      empty: `Nothing yet. ${w.Families} never see these.`,
      placeholder: "Prefers texts, works nights…",
    },
  };
}

/** A note's text as addFamilyNote keeps it, or null when there's nothing to keep */
export function noteText(body: string) {
  const text = body.trim().slice(0, NOTE_MAX);
  return text || null;
}

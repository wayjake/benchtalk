// Rules for keeping chat and the feed safe, as App Review (guideline 1.2) and
// Google Play's User Generated Content policy require: a filter on what can be
// posted, reports, blocks, and terms people agree to before they post. Pure
// and unit tested; the database side is moderation.server.ts.

/** The terms in force. Bump it when /terms changes, and the apps ask again. */
export const TERMS_VERSION = "2026-12-07";

export const REPORT_REASONS = ["harassment", "inappropriate", "spam", "safety", "other"] as const;
export type ReportReason = (typeof REPORT_REASONS)[number];

export const REPORT_REASON_LABELS: Record<ReportReason, string> = {
  harassment: "Bullying or harassment",
  inappropriate: "Sexual or violent content, or hate",
  spam: "Spam or a scam",
  safety: "A child may be at risk",
  other: "Something else",
};

export const REPORT_TARGETS = ["message", "post", "comment", "user"] as const;
export type ReportTarget = (typeof REPORT_TARGETS)[number];

export function isReportReason(value: unknown): value is ReportReason {
  return typeof value === "string" && (REPORT_REASONS as readonly string[]).includes(value);
}

export function isReportTarget(value: unknown): value is ReportTarget {
  return typeof value === "string" && (REPORT_TARGETS as readonly string[]).includes(value);
}

/** A report's own words, trimmed; null when there are none */
export function reportDetails(value: unknown): string | null {
  if (typeof value !== "string") return null;
  const text = value.trim().slice(0, 1000);
  return text || null;
}

/** What a report keeps of the content, so it survives the author deleting it */
export function reportExcerpt(text: string | null | undefined): string | null {
  const t = (text ?? "").replace(/\s+/g, " ").trim();
  if (!t) return null;
  return t.length > 500 ? `${t.slice(0, 499)}…` : t;
}

// --- The filter ----------------------------------------------------------------
//
// Refuses text with slurs or sexually explicit words before it's posted.
// Ordinary swearing gets through: these are adults talking about a team, and
// reports and blocks handle the rest. Matching is on whole words after folding
// case, accents and common letter swaps, so "Scunthorpe" or "class" pass.

const BLOCKED_WORDS = [
  // Slurs
  "nigger", "niggers", "nigga", "niggas", "faggot", "faggots", "fag", "fags", "kike", "kikes",
  "spic", "spics", "chink", "chinks", "wetback", "wetbacks", "tranny", "trannies", "retard", "retards",
  "coon", "coons", "gook", "gooks", "raghead", "towelhead", "beaner", "beaners", "dyke", "dykes",
  // Sexually explicit
  "porn", "porno", "pornhub", "xxx", "blowjob", "blowjobs", "handjob", "cumshot", "jizz",
  "pussy", "cunt", "cunts", "dildo", "nudes", "sexting", "onlyfans", "rape", "rapist", "pedo", "pedophile",
];

const BLOCKED_PHRASES = ["send nudes", "child porn"];

const SWAPS: Record<string, string> = { "0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "@": "a", $: "s", "!": "i" };

/** Lowercase, no accents, digits and symbols read as the letters they stand in for */
export function foldText(text: string): string {
  return text
    .normalize("NFKD")
    .replace(/[̀-ͯ]/g, "")
    .toLowerCase()
    // Only inside a word, so "3 bags" stays a number and "nudes!!" ends at the s
    .replace(/(?<=[a-z])[013457@$!]+(?=[a-z])/g, (run) => [...run].map((c) => SWAPS[c] ?? c).join(""));
}

const blocked = new Set(BLOCKED_WORDS);

/** True when the text has a word BenchTalk doesn't allow */
export function isObjectionable(text: string | null | undefined): boolean {
  if (!text) return false;
  const folded = foldText(text);
  // Letters spread out with dots, dashes or spaces ("p.o.r.n") count as one word
  const joined = folded.replace(/\b([a-z])[.\-_*\s](?=[a-z]\b)/g, "$1");
  for (const version of [folded, joined]) {
    const words = version.split(/[^a-z]+/).filter(Boolean);
    if (words.some((w) => blocked.has(w))) return true;
    const spaced = ` ${words.join(" ")} `;
    if (BLOCKED_PHRASES.some((p) => spaced.includes(` ${p} `))) return true;
  }
  return false;
}

export const OBJECTIONABLE_MESSAGE = "That has a word BenchTalk doesn't allow. Change it and try again.";

/** Whether someone has agreed to the terms in force */
export function hasAcceptedTerms(accepted: string | null | undefined): boolean {
  return accepted === TERMS_VERSION;
}

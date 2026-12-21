// Who runs BenchTalk and how to reach them, for the legal pages (/privacy,
// /terms, /support, /child-safety). Change them here and every page follows.
// When the terms change in substance, bump TERMS_VERSION in moderation.ts too.

export const LEGAL = {
  company: "J&B General, LP",
  address: "3225 McLeod Dr, Las Vegas, NV 89121",
  email: "support@benchtalk.app",
  /** Whose laws govern the terms */
  governingLaw: "California",
  /** The date shown as "Last updated" on each page, YYYY-MM-DD */
  updated: "2026-12-21",
} as const;

/** "December 18, 2026", from a calendar date, whatever the server's time zone */
export function legalDate(iso: string): string {
  const [y, m, d] = iso.split("-").map(Number);
  return new Date(Date.UTC(y, m - 1, d)).toLocaleDateString("en-US", { month: "long", day: "numeric", year: "numeric", timeZone: "UTC" });
}

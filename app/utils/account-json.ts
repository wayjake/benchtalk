// What the apps' Settings screen shows, as JSON (GET /api/v1/account). Pure,
// unit tested (account-json.test.ts). Fields are listed one by one, never
// spread from a row, so nothing new leaks into the API by accident.

import { NOTIFY_CATEGORIES, wantsNotification, type NotifyPrefs } from "./notify.ts";

export type NotificationJson = {
  kind: string;
  label: string;
  detail: string;
  /** Can't be turned off (team announcements) */
  locked: boolean;
  /** Whether this kind comes as a push */
  push: boolean;
  /** Whether it also comes by email, or null when it can't come by email */
  email: boolean | null;
};

/** Each kind of notification this person can get, with their choices. Coach-only kinds only for someone on a team's staff, as on the web. */
export function notificationsJson(prefs: NotifyPrefs, coach: boolean): NotificationJson[] {
  return NOTIFY_CATEGORIES.filter((c) => coach || !c.coachOnly).map((c) => ({
    kind: c.kind,
    label: c.label,
    detail: c.detail,
    locked: Boolean(c.locked),
    push: wantsNotification(prefs, c.kind, "push"),
    email: c.email ? wantsNotification(prefs, c.kind, "email") : null,
  }));
}

/** The name a person saves, trimmed; null when it's empty. */
export function cleanName(name: string): string | null {
  const trimmed = name.replace(/\s+/g, " ").trim();
  return trimmed ? trimmed : null;
}

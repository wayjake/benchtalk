# Demo data for UX screens

Fills a local database with one fictional team, the Riverside Rockets (U12, 9v9,
Fall 2026), so every screen has something realistic on it for screenshots and
design reviews: roster and families, games, practices and a tournament, RSVPs,
jobs, team chat, a direct thread, a group and a channel, an announcement, the
photo feed, tasks, two emails to sort (Johan writing from his work address, and a
clinic's auto-reply), staff notes on the Lopez family, three reports in Dana's thread with the Haddad
family (two open, one dismissed), and Finances (expenses,
invoices, payments, a claim and a Venmo email waiting to be matched).

**It erases every table first** (except formations, positions and the migration
log). Run it in a worktree with its own copy of `data/dev.db`, never the main
checkout's unless you mean to lose that data.

```sh
npx tsx scripts/demo/seed.ts          # seeds data/dev.db, prints the ids worth opening
npx tsx scripts/demo/paylink.ts       # prints one family's /pay link
```

- `guard.ts` runs before anything from `app/`: it refuses to start when
  `TURSO_URL`/`TURSO_TOKEN` are set or `DATABASE_URL` isn't a `file:` URL, and it
  unsets the Resend, VAPID and Ably keys so sending invoices emails and pushes
  nothing.
- Pay links in the invoices use `DEMO_APP_URL` (default `http://localhost:5173`),
  so set it to the dev server you'll screenshot.
- The feed photos are the JPEGs in `assets/` (JPEG, not SVG, so the iOS app can
  show them), plus a three-second video and its poster made by
  `swift scripts/demo/make-video.swift scripts/demo/assets` (no ffmpeg needed).
  The seed copies them to `public/demo/` (gitignored) and the posts point at
  `/demo/<name>`; the API makes those addresses absolute.
- Dates are fixed around early December 2026, so "next game" and "past" are
  relative to that, except a Canyon Comets game a week from the day it runs and a
  cancelled practice the day after it, which are always ahead. Move them if the screens need to look current later.
- The schema moves on: if the seed fails on a column, fix the seed to match.

## Logins

Every password is `Testing123`.

| Who | Email |
|---|---|
| Coach (owner) | `coach@demo.benchtalk.app` (Sam Ortega) |
| Assistant coach | `priya@demo.benchtalk.app` |
| Coach who handles money | `dana@demo.benchtalk.app` |
| Parent | `jordan.kim@example.com` (Mia Kim's family) |
| Parent | `maria.lopez@example.com` (Ava and Ruby Lopez) |

## A fresh database from the schema

Replaying `drizzle/` onto an empty file fails: the base tables came from an
early `push`, so the first migrations alter tables nothing created. To build
a current `data/dev.db` (for example when an old one still has integer ids),
make it from the schema, then seed it:

```sh
mv data/dev.db data/dev.db.old   # keep the old one until the new one works
npx drizzle-kit export --sql | grep -v '^🔧' | sed 's/--> statement-breakpoint//' | sqlite3 data/dev.db
DATABASE_URL=file:./data/dev.db npx tsx app/db/seed.ts           # formations and positions
DATABASE_URL=file:./data/dev.db npx tsx scripts/demo/seed.ts     # the Riverside Rockets
```

The new file has no `__drizzle_migrations` log; local work applies migration
SQL with `sqlite3` anyway. With email unset (`RESEND_API_KEY= EMAIL_FROM=
npm run dev`), `/api/v1/auth/email-code` returns the code as `devCode`, so the
native apps can sign in as a demo family.

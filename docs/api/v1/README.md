# BenchTalk API v1

The JSON API the native apps call. The iOS app (`ios/`) and Android app (`android/`) code against this file and the responses in `fixtures/`, which were captured from the real server with the demo team (`scripts/demo/`). Server code: `app/routes/api.v1.*.ts`, `app/utils/api.server.ts`, and the pure rules in `app/utils/api-client.ts` and `app/utils/features.ts`.

Base URL: `https://<host>/api/v1`. Locally, a worktree's dev server, such as `http://localhost:5174/api/v1`.

## Every request

| Header | Value |
|---|---|
| `BenchTalk-Client` | **Required on every call.** `ios/1.4.0 (52)`: platform (`ios` or `android`), marketing version (up to three numbers), build number in brackets (optional). Missing or malformed gets `400 client_required`. |
| `Authorization` | `Bearer bt1_…` on routes that need a sign-in. |
| `Content-Type` | `application/json` on POSTs. |

Every response carries `BenchTalk-API-Version: 1` and `Cache-Control: no-store`. The server never redirects.

## Errors

Any status other than 2xx has this body:

```json
{ "error": { "code": "invalid_credentials", "message": "That email and password don't match." } }
```

`message` is written for people: show it as is. Branch on `code`, never on `message`:

| Status | `code` | What the app does |
|---|---|---|
| 400 | `client_required` | A bug in the app: the header is missing. |
| 400 | `bad_request` | A bug in the app, or a field the person left empty. |
| 400 | `code_invalid` | Wrong or expired email code; show `message` (it counts tries left). |
| 401 | `unauthorized` | The token is missing, expired or revoked. Clear it and go to sign-in. |
| 401 | `invalid_credentials` | Wrong email or password. |
| 404 | `not_found` | No such endpoint or record. |
| 405 | `method_not_allowed` | Wrong HTTP method. |
| 426 | `upgrade_required` | This app version is below `minSupported`. Show the update screen, linking `storeUrl` when it isn't null. |
| 429 | `too_many_attempts` | Ten wrong passwords for that email in 15 minutes, on the web and in the apps together. Offer the emailed code. |
| 500 | `server_error` | Show `message`, and offer to try again. |

## Endpoints

### `GET /config`: no sign-in, answers outdated apps too

Call it on launch and whenever the app comes back to the foreground. It's the only call an app below `minSupported` still gets an answer from, so the update screen can learn `storeUrl`. Fixture: `config.json`.

- `client.status`: `ok`, `update_available` (offer the update, don't block) or `update_required` (block with the update screen).
- `links`: `privacy`, `terms`, `support` and `deleteAccount` web pages. Both stores require the privacy policy inside the app: link these from Settings, and `deleteAccount` from the account deletion screen as a fallback. (They 404 until the legal pages are published.)
- `features`: every feature id in the parity catalog (`app/utils/features.ts`) with `true` or `false` for this platform and version. Show a feature only when its id is `true`. Treat an id the app doesn't know as `false`, and a missing id as `false`.

### `POST /auth/password`

`{ "email": "...", "password": "...", "deviceName": "Sam's iPhone" }` → `200`: a token. Fixture: `auth-token.json`. For coaches, and for anyone who has a password. Errors: `invalid_credentials`, `too_many_attempts`.

### `POST /auth/email-code`

`{ "email": "..." }` → `202 { "sent": true }`, whether or not the email is on a roster, so the endpoint can't be used to look people up. The email holds a 6-digit code (also in its subject, so it shows on the lock screen) and the web sign-in link. Outside production with email not configured, the response also has `devCode`.

### `POST /auth/email-code/verify`

`{ "email": "...", "code": "123456", "deviceName": "..." }` → `200`: a token (same shape as password). Five wrong codes burn the code. The first sign-in creates the parent account and links every kid whose contacts list that email, exactly as the web's code step does. Error: `code_invalid`.

### `POST /auth/logout` (signed in)

→ `204`. Revokes this device's token only.

### `GET /me` (signed in)

Who is signed in and where they belong. Fixtures: `me-staff.json` (coach), `me-family.json` (parent).

- `terms`: `{ version, accepted }`; see `POST /terms`.
- `staff`: teams they coach that aren't archived, each with `code` (the short code every team URL uses) and `isOwner`.
- `family`: their current kids, one row per kid per team. Guests past their last day are already left out.
- Someone can be in both. The app chooses its coach or family side from these two lists, never from a role field. If both are empty, the person has nothing to open yet: show a screen that says so.

### What the stores require (signed in)

Apple and Google reject an app without account deletion, report and block, and terms agreed before posting. The full list is `docs/store-requirements.md`; `storeBlockers()` in the catalog lists what a platform still lacks.

#### `GET /account/delete` and `POST /account/delete`

`GET` → `200 { "teams": [{ "name", "nextOwner", "archived" }] }` for the confirm screen. It lists each team they own, which passes to `nextOwner`, or is archived when `nextOwner` is null. Fixture: `account-delete-plan.json`.

`POST { "confirm": true }` → `204`. It happens at once and can't be undone:
- every device is signed out, this one included; go back to Sign in;
- their feed posts, comments and likes are deleted;
- messages stay, from "Deleted account".

Put it in account settings, with one confirmation step and no more.

#### `POST /reports`

`{ "kind": "message" | "post" | "comment" | "user", "targetId", "reason", "details"?, "teamId"? }` → `201 { "id" }`. Fixture: `report-created.json`.
- `reason`: one of `harassment`, `inappropriate`, `spam`, `safety` or `other`. The labels are in `REPORT_REASON_LABELS` (`app/utils/moderation.ts`).
- `teamId` is for reporting a person: the team you're both on.
- Returns `404 not_found` if the reporter can't see the target, or is reporting themselves.

The team's staff and BenchTalk are told. After a report, offer to block the person.

#### `GET /blocks` and `POST /blocks`

`GET` → `{ "blocked": [{ "id", "name", "blockedAt" }] }`, for a Blocked people list in Settings. Fixture: `blocks.json`.

`POST { "userId", "blocked": true | false }` → `204`. The blocker stops seeing that person's messages, posts and comments, and stops getting pushes from them. Nothing tells the blocked person. Neither can start a new private thread or group with the other.

#### `POST /terms`

`{ "version": "2026-12-07" }` → `204`. `/me` has `terms: { version, accepted }`. Before someone's first post, if `accepted` is false, show the terms (`links.terms`) and an Agree button that posts `terms.version`. A stale version gets `400 bad_request`: reload `/me` and ask again.

#### Posting

Every endpoint that posts text refuses slurs and sexually explicit words with `400`, with a `message` to show as is. That covers messages, captions and comments, today on the web and later in the API.

## Tokens

- `bt1_` plus 43 URL-safe characters. Keep it in the Keychain (iOS) or the Keystore (Android), never in user defaults or logs.
- One token per device sign-in. It expires 90 days after its last use (`expiresAt` moves forward as it's used), and Sign out revokes it.
- The server keeps the platform, app version and build each device last called with. That shows who is still on an old app before a version is retired.

## Rules for both sides

**Apps**
- Decode leniently: ignore fields you don't know, and map an enum value you don't know to an `unknown` case instead of failing the whole response. The server adds fields within v1 without warning.
- Send `BenchTalk-Client` from the very first build. An app that never sent it can't be told to update.
- Handle `426` everywhere, not only on `/config`.

**Server, within v1**
- Additive only: new endpoints, new optional request fields, new response fields, new enum values (apps map them to `unknown`).
- Never remove or rename a field, change its type or meaning, make an optional request field required, or change a status code. Any of these makes `/api/v2`, served beside v1.
- Retiring v1: stop shipping app builds that call it, raise `minSupported` past the last build that does (so those apps show the update screen), and remove v1 once `api_sessions` shows no recent calls on `api_version = 1`.

## Feature switches

- A feature is `true` in `/config` when its status for that platform in `app/utils/features.ts` is `beta` or `live` and the app version is at least its `since`.
- `NATIVE_FEATURES_OFF` (a Vercel env var, comma separated) turns features off without an app release: `messages.groups` for every platform, `ios:messages.groups` for one. Changing an env var on Vercel needs a redeploy of the server, not of the app.

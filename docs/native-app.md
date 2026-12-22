# Native apps: plan

BenchTalk on iOS first, then Android, with the same features as the web (feature parity). This plan covers the flows, navigation, the order of work, what the web does that native has to do another way, and the decisions still open. Decisions use the roadmap's convention: **Decided** with a date, or **Decide** (still open). **Built, confirm** marks a choice the groundwork already uses, which still needs a yes. Check here before building on an open one.

Sources:
- **UX flows artifact** (screenshots of all 35 screens and the six loops between coaches and families): https://claude.ai/artifact/TB8uWrwcdzdiYDtwMpNMgD. Screen ids below (`coach-03-event`, `family-01-schedule`) are that artifact's ids.
- **Native UI drafts** (iPhone, BenchTalk design system): https://claude.ai/artifact/MVSrJNhaUsUUQpNY8UDthK. Phase 0 sign-in (playable), the family Schedule, Messages, Finances and notification ask, and the coach Home, team switcher and Team tab.
- **API contract**: `docs/api/v1/README.md` and `docs/api/v1/fixtures/`.
- **Parity catalog**: `app/utils/features.ts`.

## Where things live

| Folder | What |
|---|---|
| `ios/` | SwiftUI app. Project generated with xcodegen, linted with SwiftLint. |
| `android/` | Kotlin and Jetpack Compose app (`android/README.md`). Gradle, linted with Android Lint. |
| `docs/api/v1/` | The API both apps code against, with JSON fixtures captured from the real server. |
| `app/routes/api.v1.*.ts`, `app/utils/api.server.ts` | The server side of the API. |
| `app/utils/features.ts` | Parity catalog: every feature on web, iOS and Android, served to the apps by `/api/v1/config`. |

## Decisions

1. **Native, one app per platform.** **Decided 2026-12-07:** SwiftUI in `ios/` and Kotlin with Compose in `android/`, each in its own folder with its own tooling (xcodegen and SwiftLint for iOS). The server, contract and parity catalog are shared.

2. **Quick iteration and hot updates.** **Decided 2026-12-08:** stay native and lean on server-driven switches. The App Store and Google Play don't let a compiled Swift or Kotlin app download new code between releases. What we can have:
   - While developing: SwiftUI previews in Xcode, InjectionIII for hot reload in the simulator, and Compose previews and Live Edit on Android.
   - After release, without a new build: features switched on or off from the server (`/api/v1/config`, `NATIVE_FEATURES_OFF`), an update screen forced by `minSupported`, and anything the server builds (text, lists, counts) changing as the server changes.
   - The alternative is React Native with Expo, which can push JavaScript updates to installed apps (EAS Update). That's one codebase for both platforms, but it isn't the native stack decided above.

3. **One app with both sides.** **Decided 2026-12-08:** as on the web, one app for everyone. `/me` returns `staff` teams and `family` kids, and the side follows from those, never from `users.role`. Someone on both switches from the account menu (the avatar, top right), and the app remembers their last side. Built in the iOS app (`account.sides`, beta from 0.2.0): `AppModel.side(for:)`, and the switch shows while the family schedule is on too.

4. **Which side ships first.** **Decided 2026-12-08:** the family side first. Families are phone-first and already live in the installed web app (the UX flows call the phone build "the product for them"); coaches work on a laptop and can keep using the web while their side is built. The other order also works, because Phase 0 serves both.

5. **Coach navigation.** **Decided 2026-12-15:** **Home · Schedule · Messages · Finances · Team** (the web has 9 coach tabs; an iPhone tab bar holds 5).
   - Home is the Overview with Needs you.
   - Schedule holds games, practices and tournaments, the event page, lineups and Game day.
   - Messages has Announcements as a second segment, as on the web.
   - Team is a list: Roster, Families, Tasks, Jobs by family, Feed, Team settings, each with its badge.
   - The team name at the top opens the team switcher (Slack's workspace sheet).
   - Not chosen: Tasks or Feed in the tab bar with Finances under Team.
   - Built in 0.14.0 (`CoachHome`): Home is in the app; the other tabs and the Team list open the web until their loops land.

6. **Family navigation.** **Decided 2026-12-08:** **Schedule · Messages · Feed · To do · Finances**. Settings moves to the avatar, matching the coach side. With kids on several teams, the lists merge every team, as the web does.

7. **Minimum iOS version.** **Decided 2026-12-08:** iOS 26, the current release and the one before it (iOS 27 and 26 in December 2026). Set in `ios/project.yml`; the app can use Liquid Glass and the iOS 26 APIs without availability checks.

8. **Push.** **Decided 2026-12-08, built for iOS 2026-12-10** (beta from 0.9.0): APNs directly for iOS (a token key, sent from the server over HTTP/2, `utils/apns.server.ts`), and FCM for Android (HTTP v1 with the Firebase service account, `utils/fcm.server.ts`, server side built 2026-12-21; data-only messages the app turns into notifications). `device_push_tokens` (migration 0043) sits beside `push_subscriptions`, and `sendPush` sends to both, so `notifyPrefs` and every notification kind work unchanged. The app asks once, after the first RSVP or message (its own screen, then iOS's), and Settings has This phone with Send a test notification. Tapping a push opens its `url` as a screen (`PushRoute`); coach pages open on the web until the coach side is built.

9. **Realtime.** **Decide.** The web uses Ably, billed per monthly active user, with `@ably/pubsub-device` required (the old `ably` package is refused). Check which Ably native SDKs are billed the same way before adding them. Until then, native can reload on push and on returning to the foreground, the way pages poll today without `ABLY_API_KEY`.

10. **API versioning.** **Built, confirm:** versioning by path, `/api/v1`. Every request names its app (`BenchTalk-Client: ios/1.4.0 (52)`). Within v1, changes are additive only; a breaking change makes `/api/v2`, served beside v1 until `api_sessions` shows no app still calling v1. Rules: `docs/api/v1/README.md`.

11. **Parity store.** **Built, confirm:** a catalog in code (`app/utils/features.ts`, unit tested), not a database table. Each feature has a status per surface (`live`, `beta`, `building`, `planned`, `never` with a reason) and the app version it arrived in (`since`). `/api/v1/config` turns that into on or off for the calling app. Kept in code so a change is reviewed and versioned with the code that implements it; `NATIVE_FEATURES_OFF` is the switch that needs no code change. If product people need to edit it without a deploy, a table can override the catalog later.

## Phases

Each phase lists its screens (UX flow ids), feature ids, and the v1 endpoints it adds. An endpoint ships to production before the app build that calls it.

### Phase 0: groundwork

- **Screens:** sign-in (`entry-02-login`, `entry-05-magic-link`), the update screen, "nothing here yet", and side and team pick.
- **Features:** `auth.password`, `auth.email-code` (iOS beta from 0.1.0).
- **Server, done:** `GET /config`, `POST /auth/password`, `POST /auth/email-code`, `POST /auth/email-code/verify`, `POST /auth/logout`, `GET /me`. Bearer tokens per device (`api_sessions`) and a limit on password guessing (`login_failures`), in migration 0041.
- **iOS, built (2026-12-08):** the app shell, the Keychain token, the client header on every call, lenient decoding, the `/config` gate with the update screen, sign-in, and a home screen that shows `/me` and opens each team on the web until its side is built. How to build and test it: `ios/README.md`.
- **Apple setup (2026-12-10):** the bundle id `app.benchtalk.ios` is registered with Push Notifications and Associated Domains, the signing team is `8W22FWVP3D` (Individual), and the APNs key `4LU927UJ84` exists (details in `ios/README.md`). The App Store Connect record is "BenchTalk: Team Communication" (Apple ID `6845820307`), since "BenchTalk" was taken on the store.

### Phase 1: family core

The loops families are part of, end to end on the phone.

| Loop | Native steps | Features | API to add |
|---|---|---|---|
| Invite → join | Invite email opens the app (Universal Link on `/join/:code`), confirm, kids linked | `auth.join-invite` | **Built 2026-12-11** (iOS beta from 0.10.0): `GET /invites/:code`, `POST /invites/:code/accept`, and the association file claiming `/join/*`. Signed out, the app signs in with a code sent to the invited email, then joins |
| Schedule → RSVP | Schedule cards with RSVP per kid, Arrive by, changes marked, jobs | `schedule.family`, `schedule.rsvp`, `schedule.jobs` | **Built 2026-12-08** (iOS beta from 0.2.0): `GET /family/schedule`, `PUT /rsvps`, `POST /jobs/:id/spots`, `DELETE /jobs/:id/spots/:signupId` |
| Announcement → Got it | Messages list, team chat and channels with the announcement card and Got it, private threads with staff, replies, reactions, report and block | `announcements.got-it`, `messages.inbox`, `messages.thread`, `messages.reactions`, `messages.report-block`, `account.terms` | **Built 2026-12-09** (iOS beta from 0.3.0): `GET`/`POST /family/conversations`, `GET`/`POST /conversations/:id/messages`, `DELETE …/messages/:messageId`, `GET …/messages/:messageId/replies`, `POST …/reactions`, `POST …/ack` (Got it is keyed to the message), `POST /conversations/:id/read`. No realtime yet (Decision 9): an open thread reloads every 8 seconds. **Read receipts built 2026-12-14** (iOS 0.12.0): ticks on your own messages, and tapping a message shows when it was read or who has seen it, from `receipts` on the messages page. Mark unread is staff only on the web, so it comes with the coach side |
| Task → check off | To do list, check off | `tasks.family` | `GET`/`PUT /family/tasks` (built, iOS 0.5.0) |
| Invoice → pay | Amount due, Pay with Venmo (opens Venmo) or Zelle (copy), I sent a payment | `finances.family` | `GET /family/finances`, `POST`/`DELETE /family/finances/claims` (built, iOS 0.6.0) |
| Feed | View, like, comment, post photos and video | `feed.view`, `feed.post` | Built: viewing (iOS 0.7.0: `GET /feed`, `GET /feed/posts/:id`, like, comments, delete) and posting (iOS 0.8.0: `POST /feed/uploads`, `POST /feed/posts`, `POST /feed/uploads/discard`) |

The family app's Feed shows, likes, comments and posts photos and videos in the app (from the photo library; the camera is still web only). Group chats can be read and answered in the app but not started there yet (New message is web only).

Also in Phase 1: push (`account.push`, **built 2026-12-10**, iOS beta from 0.9.0: `PUT`/`DELETE /push/device`, `POST /push/test`), Settings with household (`account.settings`, `roster.household`), **Delete my account** (`account.delete`, required by the App Store), and **report and block** (`messages.report-block`, required for user-generated content). **Built 2026-12-09** (iOS beta from 0.4.0): Settings from the account menu with name, notification switches, the calendar feed, Blocked people and Delete account: `GET`/`PATCH /account`, `PUT /account/notifications`, `POST /account/calendar/reset`. **Household built 2026-12-14** (iOS beta from 0.11.0): Settings → Your family adds, invites again or removes another parent, the same rules as the web (`GET`/`POST /family/household`).

### Phase 2: coach core

- **Screens:** Home (`coach-01-overview`), Schedule with the event page (`coach-02`, `coach-03`), Messages with Announcements (`coach-09` to `coach-12`), Roster and Families (`coach-07`, `coach-08`), Tasks (`coach-13`), and Finances' Payments to confirm (`coach-14`, `finances.record-payment`).
- **Loops closed:** each loop from Phase 1 now ends in the app too. RSVP counts, Got it tracking, task confirm, Record it.

### Phase 3: coach depth

- **Screens:** ~~the lineup planner~~ (`lineups.planner`, `lineups.share-link`, iOS 0.25.0, brought ahead of the rest of Phase 3 on 2026-12-19: tap a position to put a player there, a player already on the field swaps, bench, absent or injured for some quarters, formations, Copy a quarter, what changes going into each quarter, Share with families and Clear lineup; from Home's next game, the event page and past games), Game day and the AI assistant (`coach-04`, `coach-05`; the planner's menu links to them on the web); tournaments and files (`coach-06`); expenses and invoices (`coach-15`, `coach-16`); Jobs by family (`coach-17`); team settings and staff (`coach-19`, `coach-20`); coach sign-up (`entry-03-signup`).
- **Web only** (decided 2026-12-18): the printable game card (`lineups.game-card`) and roster import (`roster.import`), both done from a computer; the app's Roster links to the import.
- **Stays on the web for now:** payment account setup (Gmail forwarding is done on a computer; the app links to the page), and guided tours.

### Then Android

Same phases against the same contract, with the parity catalog showing how far it has caught up. Started 2026-12-18; setup, commands and code rules are in `android/README.md`.

**Phase 0: built** (Android 0.1.0, `auth.password`, `auth.email-code`, `account.legal`): launch, the `/config` gate with the update screen, sign-in by password or emailed code, and a home that shows `/me` and opens each team or kid on the web. Unit tests run every fixture through the decoders and `AppModel` against MockWebServer; UI tests sign in as the demo coach and a demo parent on an emulator.

**Loop 1: built** (Android 0.2.0, 2026-12-21): the family side's tabs (Schedule · Messages · Feed · To do · Finances; the last three opened on the web until loop 2), Schedule with RSVPs and jobs, Messages with replies, reactions, Got it and read receipts, Settings with notifications, the calendar feed, Blocked people and Delete account, the terms check before a first post, report then block, and push through FCM. Together they clear `storeBlockers("android")`. Push went on the same day (`account.push` beta since 0.2.0), once the Firebase project was made (`benchtalk-518420`) and a test push and a coach's chat message reached an emulator and opened the team chat when tapped.

**Loop 2: built** (Android 0.3.0, 2026-12-21): To do (check off, undo your own unconfirmed check, overdue and waiting-for-the-coach marks), Finances (amount due, Pay with Venmo in the Venmo app or browser, Zelle details to copy, I sent a payment, cancel a pending one, invoices, shares and history), the Feed (photos and videos, likes, comments, report and block, delete your own; New post through the Photo Picker, so no media permission, with the 1280px and 400px copies and video posters made on the phone and each file sent straight to UploadThing, like iOS) and Your family in Settings (add a parent or guardian, resend an invite, remove one). Videos go up as they are, like the web, never refused; from 0.4.1 one that isn't H.264 (HEVC, from phones recording in their high-efficiency setting) is converted to H.264 on the phone first, as iOS gets from its picker (decided 2026-12-21), so every browser can play it.

**Loop 3, first slice: built** (Android 0.4.0, 2026-12-21): the coach side, as iOS has it (Decision 5): Home · Schedule · Messages · Finances · Team, with the team's name at the top opening the team switcher and the menu switching between coaching and your family for someone on both sides (remembered, like iOS; family first until they switch). Home (next game with lineup progress and who's coming, Needs you, coming up, roster), the Schedule list (games, practices and tournaments, jobs, expenses, past games), and the event page (answer for a family, add, edit and delete jobs, put someone on or take them off, remind them or ask for volunteers, and Remind who hasn't answered, sent once and never retried). A coach notification opens Home or the event page; anything else, Messages, Finances and the Team rows open on the web until their loops. Next, in iOS's order: Messages (staff threads, groups, channels, announcements, emails to sort, reports), the schedule forms, roster and families, the lineup, Tasks, then Finances and expenses.

**Decided 2026-12-21:**
- **Minimum Android 10 (API 29)**, targeting 17 (API 37).
- **Application id** `app.benchtalk.android`. No public Play listing uses it; it's reserved once the app is created in Play Console, and permanent after that.
- **Google Play account:** an organization account (needs a D-U-N-S number), so no 14-day closed test with 12 testers before publishing.

**Built, confirm:**
- **Stack:** Compose with Material 3 underneath the design system; OkHttp and kotlinx.serialization; the token encrypted with a Keystore key; navigation by hand (a tab, and a stack of screens pushed over it, in `FamilyHome` and `CoachHome`) rather than Navigation Compose.

**What iOS taught, built in from the start:**
- Release calls `https://www.benchtalk.app`, never the bare domain: it redirects, and a client can drop the `Authorization` header on a redirect to another host (iOS `21c8e88`). OkHttp's redirects are off.
- A failed `/me` right after sign-in keeps the token and shows Can't reach, instead of signing out (`517df12`).
- Always light: the palette has no dark values, so Dark Mode would grey out bars and text (`493c635`).
- Reload what's on screen when the app returns to the foreground, not only at launch (`037299c`); the next page of a list is asked for again after a reload, and a failed page shows Load more (`ca0afee`).
- Polling sets only what changed, so long lists don't redraw mid-scroll (`70d05da`). For Compose: stable keys in lazy lists, and immutable models.
- UI tests wait for a screen or sheet before tapping (`3e0b3b6`); Compose's `waitUntil` does the same.
- New for Android: a debug build must declare and be granted `ACCESS_LOCAL_NETWORK` to reach the dev server from an Android 17 emulator.

**Loops.** Android catches up a group at a time, bigger than the iOS loops because the API, fixtures and catalog entries already exist and the iOS screens are the reference: (1) the family app shell with Schedule and RSVPs, Messages and Settings with Delete account, push through FCM (server support built beside APNs; needs the Firebase project), and report and block, which together clear `storeBlockers("android")`; (2) To do, Finances, the Feed and the household; (3) the coach side's five tabs; (4) Phase 3. Each loop bumps `versionName` and the catalog's `since` together and ends with the ship checklist, like iOS.

## Patterns to borrow (Mobbin, iOS)

Mobbin has no youth-sports team apps (no TeamSnap, Spond or Heja), so these come from apps that solve the same problem elsewhere.

- **Sign in with an emailed code.**
  - [Netflix](https://mobbin.com/flows/1c2c93fb-4c7b-46e5-adcb-8cfbeeebc217): the email shown with Change, six code boxes on the number pad, "expires in 15 minutes", Resend.
  - [Claude](https://mobbin.com/flows/34ee8283-6a62-4b6e-b6d2-970e86c495ee): a "Check your email" card and Change email address.
  - [v0](https://mobbin.com/flows/0568fe34-9298-4861-8239-c755312f65d7): code entry in one sheet.
  - For BenchTalk: one email field for everyone, with "Use a password" for coaches. Then six boxes with `textContentType(.oneTimeCode)`, and the error naming tries left, as the server says.
- **Switching teams.**
  - [Slack workspaces](https://mobbin.com/flows/01973c60-f2aa-4401-9069-bc2b2e45669b): a sheet listing each workspace with an unread badge, and Add at the bottom. That fits the coach's team switcher, with "Archived teams" at the bottom.
  - [Apple Sports](https://mobbin.com/flows/0e44867d-e9be-48f3-bad0-4c6ea550973a): "My Teams" in a top-right menu with the account.
- **RSVP on a card.**
  - [GroupMe calendar](https://mobbin.com/screens/9e3a8431-a646-40dc-98ee-ec4f9f4149ff): "I'm in" and "Can't go" right on the event card, the date in a tile. That's our DateTile.
  - [Nike Run Club](https://mobbin.com/screens/8faabc86-497c-4c8e-881b-cd14d249908f): a "You are going!" state, and a confirming sheet when backing out. That suits "Can't do it" on a job.
- **Messages list.**
  - [Slack home](https://mobbin.com/screens/88b48179-4bd1-40ae-8c56-0c978ffe835c): sections for Unread, Channels and Direct messages, matching our Channels / Direct messages sections.
  - [WhatsApp chats](https://mobbin.com/screens/d99c7f08-a809-45c7-8fbd-8a1f1f3a135c): All / Unread / Groups chips over one list.
- **Money.**
  - [Splitwise group](https://mobbin.com/screens/e0d16eba-18ae-4a6f-bd5a-0c7ac71d06c3): the balance in one line, then one strong Settle up button, then activity by date. That maps to the family Finances page: amount due, Pay, history.
  - [Monzo](https://mobbin.com/screens/0d05e08e-2846-48fa-b63d-fe72446607e1): Settle up as a row with what's owed, and history under it.
  - [GoPay settlement](https://mobbin.com/screens/005a4a08-fb29-4032-bd5d-e64864d0a81e): ticking people off as settled, like the coach's Record it.
- **To do.**
  - [Liven](https://mobbin.com/screens/830acd26-9c41-4a51-a754-0ce158b73563): "3 of 4 completed" and round checks that strike through.
  - [Attio](https://mobbin.com/screens/24d97071-f951-4c50-b21a-cabe794fe10e): due-date chips that turn red when late.
- **Asking for notifications.** [Fiverr](https://mobbin.com/screens/e2850f27-2a8a-4ad9-821d-f171b26ae0d7) and [Rocket Money](https://mobbin.com/screens/1edc69d2-fa8c-4634-bc57-baa20885330a): one screen that says what you'll get, with Allow and Not now, before the system prompt.
  - BenchTalk has the reason ready: "Know when practice moves."
  - Ask after the first RSVP or the first message, not at launch.

## What native doesn't get from the web for free

Each needs building, on the server, in the app, or both:

- **Sign-in.** Cookies become bearer tokens per device. Done in Phase 0, and a password reset signs every phone out. Ten wrong passwords for one email in 15 minutes lock password sign-in on the web and in the apps together (`utils/login-throttle.server.ts`).
- **Push.** Web Push subscriptions don't reach a native app. Native needs device tokens (APNs; FCM for Android) and `sendPush` sending to them (Decision 8). Done for iOS: tapping a push opens the same deep link the web push opens.
- **Email links that open the app.** Invite, sign-in link, pay link, Got it and to-do links (`/join`, `/user/magic-link/:token`, `/pay`, `/ack`, `/todo`, `/invite`) need Universal Links:
  - an `apple-app-site-association` file from `/.well-known/` (built 2026-12-11: `routes/well-known.ts` serves it from `utils/universal-links.ts`, claiming `/join/*` only; every other `.well-known` request still gets 204), and the matching Android App Links file;
  - sign-in links: asked for in the app (`POST /auth/email-code`), the email links to `/app/sign-in/<token>`, which the app claims and signs in with (`POST /auth/link`, `auth.email-link`, built 2026-12-11); asked for on the web it's `/user/magic-link/<token>`, never claimed, so it opens the browser it was asked from;
  - claim a path only once the app has a screen for it: a claimed link never opens in Safari for someone with the app. Phones read the file through Apple's CDN when the app is installed or updated, so the server change must be live before the build that needs it;
  - each link must keep working in a browser for people without the app.
- **Photo and video sizes.** The browser makes the 320px player photo and the 1280px and 400px feed copies and video poster (`utils/media-derivatives.client.ts`). The apps make the same sizes before uploading (iOS: `MediaPrep`). UploadThing has no native SDK, so `POST /api/v1/feed/uploads` runs its route handler for the app and hands back presigned URLs; the app then sends each file straight to UploadThing as a multipart PUT, the way UploadThing's React Native client does.
- **Realtime.** Ably on native is still open (Decision 9).
- **Sending without losing messages.** The web keeps unsent messages in an outbox until the server has them. iOS keeps them in memory with a `clientId`, so a retry posts once (Retry and Discard on the message); they're lost if the app is closed before they're sent.
- **Phone details the web worked around.**
  - Dynamic Type, safe areas, haptics, pull to refresh and the launch screen all come with the platform. Drop the PWA install sheet and `?install=1`.
  - The calendar feed stays a subscribed link (`webcal://`).
  - Venmo opens through its URL as today.

## App Store and Google Play

Everything both stores require, with sources, owners and status: **`docs/store-requirements.md`** (checked 2026-12-07). Before a submission, `storeBlockers(platform)` in `app/utils/features.ts` must be empty.

- **Done on the server:**
  - account deletion (API and `/delete-account`);
  - reports, with a staff Reports page and an email to BenchTalk;
  - blocks;
  - the word filter;
  - terms acceptance;
  - the links in `/config`.
- **Each app builds:**
  - Delete account in Settings;
  - Report and Block on messages, posts, comments and people;
  - the terms prompt before the first post;
  - privacy and support links.
  - **iOS also:** a privacy manifest (done, `ios/BenchTalk/Resources/PrivacyInfo.xcprivacy`) and Xcode 26.
  - **Android also:** API 36, the Photo Picker and the notification permission.
- **Waiting on Jake:**
  - review accounts on production;
  - a personal or organization Google Play account.
- **Keep from earlier checks:**
  - Don't pick the Kids category, and keep "for kids" wording out of the listing.
  - Venmo and Zelle for team costs are fine outside in-app purchase (3.1.3(e)); explain it in the review notes and ship the US storefront first.
  - Sign in with Apple isn't required without a social login (4.8).
  - A native app with push, chat, a feed and uploads clears minimum functionality (4.2).

## Parity

`app/utils/features.ts` is the only list: every feature, its status on web, iOS and Android, and the app version it arrived in. Nothing here copies it, so it can't go stale. `paritySummary()` gives the counts per surface and `storeBlockers(platform)` what a store submission still needs.

Keeping it current (rule in `CLAUDE.md`, 22g): a new web feature gets an entry in the same change, and a feature that ships in an app moves to `beta` or `live` with its `since` in the same pull request. `app/utils/parity-guard.test.ts` runs in CI and fails until every route in `app/routes.ts` names the catalog features it serves.

## Next steps

### Parity queue (iOS)

Asked 2026-12-09: keep going loop by loop until the iOS app does everything the web does. Parity means every feature the catalog (`app/utils/features.ts`) has live on the web is `beta` or `live` on iOS, or `never` with a reason the user agreed to (Claude proposes `never`, never sets it alone). Android follows the same queue afterwards.

One loop is one group below, in its own worktree: the v1 API (pure JSON module with tests, the web sharing the server code, docs and fixtures), the iOS screens with unit and UI tests against the demo team, the catalog's `since` and `ios/project.yml` version bumped together, then the ship checklist in `CLAUDE.md`. Each loop ends by asking the user to merge its `preview` → `main` PR; their merge starts the next loop. A resumed session reads the catalog and this list, takes the first group not done, and checks `app/routes.ts` for the `api/v1` routes that already exist and `scripts/demo/seed.ts` for the tab's demo data before sizing it.

1. ~~Settings and Delete account~~ (`account.settings`, `account.delete`, `schedule.calendar-feed`): iOS 0.4.0.
2. ~~To do~~ (`tasks.family`): iOS 0.5.0.
3. ~~Family Finances, with I sent a payment~~ (`finances.family`): iOS 0.6.0.
4. ~~Feed~~: view (`feed.view`) iOS 0.7.0, post (`feed.post`) iOS 0.8.0. Taking a photo or video with the camera from the composer is still web only.
5. Family odds and ends, one PR each: ~~household~~ (`roster.household`, iOS 0.11.0), ~~invite links~~ (`auth.join-invite`, iOS 0.10.0), ~~read receipts~~ (`messages.thread`, iOS 0.12.0; Mark unread is staff only on the web and comes with the coach side), ~~group chats~~ (`messages.groups`, iOS 0.13.0: New message, the group's people, rename, add, remove and leave; a channel's topic and members with Leave, though `messages.channels` stays planned until staff can make and manage them on the coach side).
6. The coach side, Phase 2, one PR each: ~~Home and switching teams~~ (`schedule.overview`, `account.teams`, iOS 0.14.0), ~~Schedule with the event page~~ (`schedule.event`, staff jobs, iOS 0.15.0: the list, who's coming, answering for a family, Remind, jobs), ~~Messages~~ (`messages.staff`, iOS 0.16.0: the inbox, private threads with the Email switch and Try again, New message and groups, Mark unread), ~~Announcements~~ (`announcements.compose`, `announcements.tracker`, iOS 0.17.0: the segment, compose with Send a test, the tracker with Remind, Send again and Mark done; family notes come with `messages.email-sorting`), ~~channels~~ (`messages.channels`, iOS 0.18.0: New channel from the # button, and Edit, Add and remove, Archive and Unarchive from a channel's About sheet; archived channels listed last), ~~adding and editing games, practices and tournaments~~ (`schedule.staff`, iOS 0.19.0: the Schedule's Add menu, Edit on the event page with a practice's Cancel, Restore and Delete, and a tournament's page with its games, Add a game, Edit and Delete; its files and the lineup stay on the web, and Send a test of a reminder too), ~~emails to sort and family notes~~ (`messages.email-sorting`, iOS 0.20.0: Emails to sort from the Messages list, Move to a family (which opens the thread) and Ignore; a family's Notes from a private thread's toolbar and the tracker's family card, add and delete your own), ~~Reports~~ (`messages.reports`, iOS 0.21.0: from the Messages list while any are open, Remove it (asked first) and Dismiss or Mark handled, the last 30 handled below), ~~Roster~~ (`roster.players`, iOS 0.22.0: from the Team tab and Home's Roster card; add, edit and remove players with a photo (made a 320px square on the phone, uploaded straight to UploadThing), number, notes, positions and guest time, End guest access now, Past guests; a refused removal says why; importing a file links to the web, and a new youth guest's family is invited on the web until Families), ~~Families~~ (`roster.families`, iOS 0.23.0: from the Team tab; households with a line per parent, Invite, Resend and Share link, Invite all (asked first), the owner's team role menu; a family's page with how messages reach them, their RSVPs for two weeks, announcements, Message (opens the thread on the Messages tab), Notes and Edit; Add and Edit family with every parent's email and role, the players and their guest time, Save and invite and Remove family; an adult team's players are added and edited on the Roster's form, and a new youth guest's family is added straight from the Roster), ~~Tasks~~ (`tasks.staff`, iOS 0.26.0: from the Team tab; each task with how far along it is, and By family, the web's grid as a list of each family's players with a mark per task to tap to confirm or take back, and Message, which opens the family's thread on the Messages tab with their open tasks drafted in the box; a task's page with the filter chips, Confirm and Take back, notes, Select for several at once (confirm, take back, take off), Add players, Edit and Delete; New task; Remind with Send a test), ~~Finances, step 1~~ (`finances.overview`, `finances.record-payment`, iOS 0.27.0: the Finances tab's totals, Payments to confirm (Record it with who it's for, Confirm it arrived, Dismiss, each asked first), Ready to invoice, Expenses, People, Recent activity with Send receipt and Undo, How families pay; a person's page with what each share comes to, Record a payment (siblings, paid by, note, receipt), Pay back, their invoices with Copy pay link, history and Venmo note codes; expenses, invoices and payment accounts open on the web), ~~Finances step 2a, expenses~~ (`finances.expenses`, iOS 1.1.0: New expense from the Finances tab (split a total with full and half shares and rounding, or each person's own amount; refundable and how much; due date; games; who shares it), and the expense's page: the four figures, each person with their share, invoiced, paid and what's left (opening their page), History with Undo, Settle up with what it does to each person and Reopen, Match the total, Who shares it with Match RSVPs, Pay out (with a fee, from team money or a coach's own), Cover part of the cost, Refund received, Refund families, Games, receipts to open, and Edit details; uploading receipts stays on the web), ~~Finances step 2b, invoices~~ (`finances.invoices`, iOS 1.1.0: the Invoices screen from Ready to invoice, with what's ready for each family (pick who gets it, Send, asked first) and every sent invoice with its lines and Copy pay link; the invoice and receipt emails to edit with Insert and a preview; Send their invoice and Email it again on a person's page; payment accounts still open on the web), then Team: ~~settings and staff~~ (`settings.team`, `settings.staff`, iOS 1.1.0: Settings from the Team tab, with the details, arrival times and kind, the staff and their roles, and for the owner Invite, pending invites to copy or revoke, change a role, remove, Archive and Unarchive), Jobs by family, tournament files. Then Phase 3. Coach pushes still open on the web (`PushRoute` only maps `/family/...`); map `/dashboard/team/<code>/rsvps/...` to the event page and `/messages/<id>` to the thread, and do the same for Home's Needs you rows ("New from …" and the emails to sort row open the web today); the report push (`/dashboard/team/<code>/reports`) should open Reports. The coach Messages tab has no unread badge yet.

**Waiting on the user:** Decision 9 (realtime) stays open, and the app polls.

### Also

1. iOS: the Apple side is set up (bundle id, signing team, APNs key, App Store Connect record). A bank account in App Store Connect is only needed for paid apps or in-app purchases.
2. ~~Settle Decision 5 (coach navigation) before Phase 2.~~ Decided 2026-12-15.
3. Jake: the items under "Waiting on Jake" above, before the first TestFlight build goes to review.

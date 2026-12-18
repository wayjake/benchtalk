# BenchTalk for iOS

SwiftUI app for iPhone, built against the versioned API in `docs/api/v1/`. The plan, phases and open decisions are in `docs/native-app.md`; the screens come from the native UI drafts linked there.

Phase 0 is built: launch, the `/config` gate with the update screen, sign-in by emailed code or password, and a signed-in home that shows `/me`.

## Setup

- Xcode 27 (selected with `xcode-select`), and `brew install xcodegen`.
- Optional: `brew install swiftlint`. The build lints when it's installed and skips it with a warning when it isn't.
- The Xcode project is generated from `project.yml` and isn't committed. Run `xcodegen` in `ios/` after cloning, after pulling, and after changing `project.yml` or adding files. Then open `BenchTalk.xcodeproj`.

## Which server it talks to

| Build | Server |
|---|---|
| Debug | `http://localhost:5173`, the main checkout's dev server (`Config/Debug.xcconfig`) |
| Release | `https://www.benchtalk.app` (`Config/Release.xcconfig`; the bare domain redirects, and the API must not be reached through a redirect) |

A Debug run can point elsewhere with the `BENCHTALK_API_BASE` environment variable: in the scheme's Run environment, or `SIMCTL_CHILD_BENCHTALK_API_BASE` with `simctl launch`. Use that for a worktree's server (5174 and up). The signed-in home shows which server it's talking to in Debug builds.

To sign in with an emailed code without sending email, run the dev server with Resend blanked: `RESEND_API_KEY= EMAIL_FROM= npm run dev -- --port 5174 --strictPort`. The server then returns `devCode`, and Debug builds show a button to use it.

### A dev database with the demo team

The app is tested against the demo team (`scripts/demo/README.md`: the coach and parent logins, password `Testing123`). On a machine with no `data/dev.db` to copy, build one in a worktree from the current schema. Replaying `drizzle/` doesn't work from empty, because migration 0000 is commented out.

```sh
npx drizzle-kit export --dialect sqlite --schema app/db/schema.ts > /tmp/schema.sql
sed 's/--> statement-breakpoint//' /tmp/schema.sql | sqlite3 data/dev.db
DATABASE_URL=file:./data/dev.db npx tsx app/db/seed.ts             # formations and positions
DATABASE_URL=file:./data/dev.db npx tsx scripts/demo/seed.ts       # the demo team (erases everything else)
```

## Building and testing from the command line

Keep DerivedData out of `~/Work`, so Syncthing never sees it.

```sh
cd ios && xcodegen
DD=$TMPDIR/benchtalk-derived
DEST='platform=iOS Simulator,name=iPhone 17e'

xcodebuild -project BenchTalk.xcodeproj -scheme BenchTalk -destination "$DEST" -derivedDataPath $DD build

# Unit tests: the contract's fixtures, lenient decoding, and what the app does on 401, 426 and offline.
xcodebuild test -project BenchTalk.xcodeproj -scheme BenchTalk -destination "$DEST" -derivedDataPath $DD -only-testing:BenchTalkTests

# UI tests sign in for real: they need a dev server with the demo team (scripts/demo/README.md)
# and, for PushUITests, the APNs key in the worktree's .env (APNS_KEY_ID, APNS_TEAM_ID, APNS_KEY: see
# .env.example). The simulator gets real sandbox tokens, so the test push really goes through Apple.
# Without the key the send-a-test step skips itself.
# and Resend blanked, as above. They change the demo data (RSVPs, a job, Got it, a sent message,
# a report, a deleted account, a group chat), so reseed the demo team (npx tsx scripts/demo/seed.ts, on a worktree's own database)
# before running them again.
# Posting (ComposeUITests) picks the demo photo and video in the real photo picker and uploads them
# to UploadThing for real (UPLOADTHING_TOKEN in the worktree's .env); each test deletes what it
# made, files included. Put the two in the simulator's library once (boot it first):
#   xcrun simctl addmedia booted ../scripts/demo/assets/feed-video.mp4 ../scripts/demo/assets/feed-4.jpg
TEST_RUNNER_BENCHTALK_API_BASE=http://localhost:5174 xcodebuild test -project BenchTalk.xcodeproj -scheme BenchTalk \
  -destination "$DEST" -derivedDataPath $DD -only-testing:BenchTalkUITests
```

Shared steps (signing in, clearing iOS's save-password prompt, opening Settings, screenshots) are in `BenchTalkUITests/BenchTalkUITestCase.swift`; new UI tests subclass it. `CoachUITests` signs in as the demo coach and expects one team (no switcher) and the seed's rolling game as next; the demo seed adds a game a week from the day it runs, so reseed if it's been a week. `CoachScheduleUITests` adds a job to that game and deletes it again, and answers only for the last player still waiting, so the family tests' Ava, Ruby and Halftime snacks stay as the seed left them. `CoachMessagesUITests` never opens Jordan's thread with Sam (Home expects it unread) and writes only in a thread it starts with Emma's family; against a server with email set up it also checks the Email switch and Try again, and the stand-in for Resend (`scripts/dev/fake-resend.mjs`; its header says how) turns that on, never a real key. `CoachScheduleEditUITests` adds a tournament and a practice for today and deletes both again; it never saves a new game (games can't be deleted), and saves Canyon Comets unchanged. `CoachAnnouncementsUITests` reads the seed's announcement and never taps Remind; with email set up it sends one announcement to Emma's family only. `CoachReportsUITests` removes Sami Haddad's reported message and marks the report about him handled, all in Dana's private thread with the Haddads, which no other test opens; reseed before running it twice. `CoachSortingUITests` moves the seed's email from Johan into Sam's thread with Emma's family, ignores the clinic's auto-reply, and adds a note on Emma's family and deletes it again; it only reads the Lopez family's two notes, so reseed before running it twice. Run the whole suite with Resend blanked, which the sign-in and invite tests need; to check the Email switch and Try again as well, run `CoachMessagesUITests` and `CoachAnnouncementsUITests` again against the stand-in's default (refusing): `CoachMessagesUITests` expects the email to fail, and the announcement's own failure doesn't stop its test. `CoachScheduleUITests` expects a cancelled practice, which the seed puts the day after the rolling game.

Screenshots of each step are attached to the UI tests' result: open the `.xcresult` in Xcode, or `xcrun xcresulttool export attachments --path <result> --output-path <folder>`.

The unit tests read `docs/api/v1/fixtures/` directly, not copies. A new fixture fails `ContractTests` until it's given a model to decode into, so a change to the API's responses is checked against the app.

## Uploading to TestFlight

Claude uploads builds, but only after Jake says yes to that build. Ask in chat, naming the version and build number, and wait for a yes. A yes covers that one build, not the next one.

1. Bump `CURRENT_PROJECT_VERSION` in `project.yml` (App Store Connect refuses a build number it already has), and `MARKETING_VERSION` when it's a new release. Commit, with the version in the message: `fix(ios): ... (0.9.0 build 12)`.
2. Upload from that commit, with nothing uncommitted under `ios/`, so the build matches what's in git. Release builds call `https://www.benchtalk.app`.
3. Archive, then export with `destination` `upload` (`scripts/ExportOptions.plist`). Both steps sign in through the Apple account in Xcode's Settings → Accounts; there's no API key on disk. If Xcode asks for a sign-in, Jake has to do it in Xcode.

```sh
cd ios && xcodegen
OUT=$TMPDIR/benchtalk-release
rm -rf $OUT
xcodebuild archive -project BenchTalk.xcodeproj -scheme BenchTalk -configuration Release \
  -destination 'generic/platform=iOS' -archivePath $OUT/BenchTalk.xcarchive -derivedDataPath $OUT/derived \
  -allowProvisioningUpdates
xcodebuild -exportArchive -archivePath $OUT/BenchTalk.xcarchive -exportOptionsPlist scripts/ExportOptions.plist \
  -exportPath $OUT/export -allowProvisioningUpdates
```

4. The export ends with "Upload succeeded". Apple then processes the build (usually 5 to 30 minutes) before TestFlight offers it. `ITSAppUsesNonExemptEncryption` is false in `project.yml`, so no export compliance question comes up.
5. Tell Jake the version and build that went up.

## Where things are

| Folder | What |
|---|---|
| `BenchTalk/App/` | `BenchTalkApp` and `RootView` (which screen shows), `AppModel` (the launch gate, sign-in and sign-out, and the one place 401 and 426 are handled) |
| `BenchTalk/API/` | `APIClient` (the `BenchTalk-Client` header on every call), the response models, lenient decoding, errors, the Keychain token |
| `BenchTalk/Design/` | Colours (`Palette`, generated), type, and the shared views: buttons, cards, fields, chips, grounds, the lockup |
| `BenchTalk/Screens/` | Launch, welcome, sign-in and code, update required, can't connect, home, nothing here yet |
| `BenchTalk/Screens/Coach/` | The coach side: the tab bar and team switcher (`CoachHome`), Home (`TeamHomeView`), the Schedule (`CoachScheduleView`), Messages with its Announcements segment (`CoachAnnouncementsView`, `AnnouncementTrackerView`) (`CoachMessagesView`, which opens the family side's `ThreadView`: the server's `side` and `delivery` add Mark unread and the Email switch) and the event page with its job form and Remind sheet (`StaffEventView`, `StaffEventSheets`), Reports (`ReportsView`), Emails to sort (`EmailsToSortView`) and a family's notes (`FamilyNotesView`, from a private thread and the tracker). Tabs not built yet open the web |
| `BenchTalk/Screens/Family/` | The family side: the tab bar (`FamilyHome`), the Schedule tab with RSVPs and jobs (`ScheduleView`, `ScheduleModel`, `EventCard`, `EventActions`). Tabs not built yet open the web |
| `BenchTalk/Screens/Family/Feed/` | The Feed tab: posts newest first (paged), photos and video (`VideoScreen`), likes, a post with its comments (`PostView`), report and block; New post (`ComposeView`, `ComposeModel`): photos and videos upload as they're picked, with the copies the web makes (`MediaPrep`) |
| `BenchTalk/Screens/Family/Finances/` | The Finances tab: what the family owes, Pay on Venmo, Zelle details to copy, I sent a payment (`ClaimSheet`), invoices, shares and history. Money is whole cents, formatted and read in `API/Money.swift` |
| `BenchTalk/Screens/Family/Todo/` | The To do tab: open and waiting tasks, Done and Undo, Show done (`TodoView`, `TodoModel`, kept by `FamilyHome` for the badge) |
| `BenchTalk/Screens/Settings/` | Settings from the account menu, on both sides: name, notification switches, the calendar feed, Your family (families: add, invite or remove another parent, `HouseholdCard`), Blocked people, Delete account (`SettingsView`, `SettingsModel`, `DeleteAccountView`) |
| `BenchTalk/Screens/Family/Messages/` | The Messages tab: the list (`MessagesView`, `MessagesModel`), a conversation or a thread of replies (`ThreadView`, `ThreadModel`, with the outbox and polling), one message with its cards, menu and read receipts (`MessageRow`), the terms sheet and Blocked people (`SafetyViews`) |
| `BenchTalk/Resources/` | The asset catalog (colours, icon, brand images, all generated) and the fonts with their licences |
| `scripts/assets.ts` | Builds the colours and brand images from the design system |

## Rules for the code

- **Contract.** Follow `docs/api/v1/README.md`. Decode leniently: optional fields where the app can do without, unknown enum values become `.unknown` (`UnknownCaseDecodable`), and a feature is on only when `/config` says `true`. Branch on an error's `code`, and show its `message` as is.
- **Failures.** Calls go through `AppModel`, so `unauthorized` signs out and `upgrade_required` shows the update screen from any call. `invalid_credentials` is also a 401 and must not sign out. A failure to connect never signs anyone out.
- **Feature switches.** Add a `FeatureID` when the app starts showing a catalog feature, and gate the screen on `model.isOn(_:)`. In the same pull request, move its iOS status in `app/utils/features.ts` to `beta` with its `since` version (CLAUDE.md, 22g).
- **Colours.** Colour names come from `docs/design-system/tokens.json` through `Palette`, chosen by `docs/design-system/color-guide.md`. Never a hex in Swift. After changing tokens or `brand/`, run `node ios/scripts/assets.ts` from the repo root. Colours only the app needs go in its `native` list.
- **Type.** Use the `Font.bt…` styles: Barlow Semi Condensed for display, Geist for the rest. They scale with Dynamic Type.
- **Concurrency.** Swift 6, with the app target isolated to the main actor by default. Plain data types (the API models) are `nonisolated`. Test targets are nonisolated, and tests that touch app UI types are marked `@MainActor`.
- **Versions.** `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` (digits only) in `project.yml` make the client header, `ios/0.1.0 (1)`. The server's `minSupported` is compared against the marketing version.

## Not decided yet

These are placeholders in `project.yml` until they're decided (`docs/native-app.md`):

- **Bundle id**: `app.benchtalk.ios`, registered 2026-12-10 with Push Notifications and Associated Domains. Don't change it: push, Universal Links and the store listing use it.
- **Signing team**: `8W22FWVP3D` (Jacob Berg, an Individual membership, so the App Store names Jacob Berg as the seller). Automatic signing, so a phone build works once the phone is signed in to Xcode's account.
- **Universal Links**: `applinks:www.benchtalk.app` (`project.yml` entitlements); the server's file is `app/utils/universal-links.ts` and claims `/join/*` (invites, `InviteSheet`) and `/app/sign-in/*` (sign-in links asked for in the app, `AppModel.useSignInLink`). Only `www`: the bare domain redirects, and iOS won't follow a redirect for the file. Debug builds can't be handed a link by iOS (the file names the signed app, and it lives on production), so `InviteUITests` passes it with `-openLink <url>`; only a TestFlight build shows that tapping a link in Mail opens the app. Pasting a link into Safari's address bar never opens an app. `InviteUITests` and `SignInLinkUITests` need Resend blanked (they use the dev code and `devLink`), and `InviteUITests` the demo invite `demo0invite1` (reseed after a run).
- **Push key**: APNs auth key `4LU927UJ84` ("BenchTalk APNs", sandbox and production, team-wide). Apple gives the `.p8` file once; Jake keeps it in his AppleCerts folder. The server reads it base64-encoded from `APNS_KEY` (with `APNS_KEY_ID` and `APNS_TEAM_ID`), on Vercel production only. Builds Xcode installs get sandbox tokens and TestFlight builds production ones (`PushCenter.environment` tells the server).
- **App Store Connect**: "BenchTalk: Team Communication" (Apple ID `6845820307`, SKU `benchtalk-ios`, English (U.S.)), made 2026-12-10. "BenchTalk" alone was taken on the store; the name under the icon is still BenchTalk. The store name can change with each release (30 characters at most).

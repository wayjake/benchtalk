# BenchTalk for Android

Kotlin and Jetpack Compose app for Android phones, built against the versioned API in `docs/api/v1/`, the same contract the iOS app uses. The plan, phases and open decisions are in `docs/native-app.md` (Android has its own section there).

Phase 0 is built: launch, the `/config` gate with the update screen, sign-in by emailed code or password, and a signed-in home that shows `/me` and opens each team or kid on the web. Since 0.2.0 a family gets the family side: Schedule (RSVPs, jobs), Messages (list, thread, replies, reactions, Got it, read receipts, report and block), Settings (notifications, calendar, blocked people, Delete account), with Feed, To do and Finances opening on the web for now. Coaches with no kids keep the Phase 0 home.

## Setup

- JDK 17: `brew install openjdk@17`, then `export JAVA_HOME=/opt/homebrew/opt/openjdk@17`.
- The Android SDK (Android Studio installs it in `~/Library/Android/sdk`): `export ANDROID_HOME=~/Library/Android/sdk`. Gradle also reads `sdk.dir` from `android/local.properties`, which Android Studio writes and git ignores.
- SDK platform 37.2, which Compose 1.13 needs (`compileSdk` 37, minor level 2): `$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager "platforms;android-37.2"`. Use the SDK's own `sdkmanager` and `avdmanager`; Homebrew's copies don't know the 37 images.
- Gradle comes from the wrapper (`./gradlew`, 9.9.4, checked by its sha256). Open `android/` in Android Studio, or run everything below from `android/`.

## Which server it talks to

| Build | Server |
|---|---|
| Debug | `http://10.0.2.2:5173`: the emulator's name for the Mac, so the main checkout's dev server |
| Release | `https://www.benchtalk.app` (the bare domain redirects, and the API must not be reached through a redirect) |

Point a Debug build at a worktree's server (5174 and up) with a Gradle property: `./gradlew installDebug -Pbenchtalk.apiBase=http://10.0.2.2:5174`. It's compiled in (`BuildConfig.API_BASE`), so build again to change it. The signed-in home shows which server it's talking to in Debug builds.

Two things the emulator needs from the Mac side:

- **Local network permission.** Android 17 keeps an app that targets it off the local network, 10.0.2.2 included, until it's granted `ACCESS_LOCAL_NETWORK`. Without it every call times out after 15 seconds and the app shows Can't reach BenchTalk, while `adb shell nc 10.0.2.2 5174` still works, because the shell isn't an app. Debug builds declare it (`src/debug/AndroidManifest.xml`) and ask before the app starts, a prompt Android words as "find, connect to, and determine the relative position of nearby devices" (tap Allow); grant it ahead with `adb shell pm grant app.benchtalk.android android.permission.ACCESS_LOCAL_NETWORK`. Release builds never declare it.
- **Plain HTTP.** Only Debug may use `http://`, and only to 10.0.2.2, localhost and 127.0.0.1 (`src/debug/res/xml/network_security_config.xml`).
- **Feed uploads need `localhost`.** In development UploadThing reports a finished upload back to the dev server at the address the app called, and the Mac can't reach 10.0.2.2, so each file waits on Uploading for ever. To post on the emulator, build with `-Pbenchtalk.apiBase=http://localhost:5174` and run `adb reverse tcp:5174 tcp:5174` (again after each emulator start). Production isn't affected.
- **The emulator's video decoders fail.** The emulator's H.264 and HEVC decoders (`c2.goldfish.h264.decoder`, `c2.goldfish.hevc.decoder`) fail on clips that play everywhere else, so a feed video shows "This video can't play on this phone" there. Phones are fine; to watch one on the emulator, use a phone or the web. Converting an HEVC video still works there, because `VideoConvert` retries with Android's software decoder (`c2.android.hevc.decoder`).

To sign in with an emailed code without sending email, run the dev server with Resend blanked: `RESEND_API_KEY= EMAIL_FROM= npm run dev -- --port 5174 --strictPort`. The server then returns `devCode`, and Debug builds show a button to use it. The dev database needs the demo team (`ios/README.md`, "A dev database with the demo team", works for both apps).

## Push (Firebase Cloud Messaging)

The app gets pushes through FCM as data-only messages (`title`, `body`, `url`, `tag`) and builds every notification itself (`push/PushService.kt`), so a tap always goes through `MainActivity` and `PushRoute`, like iOS. Firebase is set up without the google-services Gradle plugin: `app/build.gradle.kts` reads `app/google-services.json` when it's there and compiles its four values into `BuildConfig`, and `FirebasePush` starts Firebase from them. Without the file the app builds and runs with push off (Settings hides This phone).

- The Firebase project is "BenchTalk", with an Android app for `app.benchtalk.android`. Its `google-services.json` goes in `app/` and is committed: it holds only the app's public client ids, not secrets. Made 2026-12-21, in the Google Cloud project `benchtalk-518420` (robolike.com), on the Blaze plan because the project has billing on; Cloud Messaging is free. Google Analytics is off.
- The server sends through the FCM HTTP v1 API with the project's service account (`FCM_SERVICE_ACCOUNT`, base64 JSON, production only; `app/utils/fcm.server.ts`). A dev server without it answers Send a test notification with 503.
- The token is saved (`PUT /api/v1/push/device`) only while notifications are allowed on the phone, and taken back (`DELETE`) when they're not, so the server never thinks a phone with notifications off gets them.
- Android 13 and up ask for `POST_NOTIFICATIONS` after the app's own sheet, shown once after the first RSVP or message. UI tests grant it ahead (`GrantPermissionRule`), or with `adb shell pm grant app.benchtalk.android android.permission.POST_NOTIFICATIONS`.
- Try a notification's link without Firebase: `adb shell am start -n app.benchtalk.android/.MainActivity -a app.benchtalk.android.OPEN_PUSH --es url /family/messages/<conversation id>`.

## Building and testing from the command line

```sh
cd android
export JAVA_HOME=/opt/homebrew/opt/openjdk@17 ANDROID_HOME=~/Library/Android/sdk

# Unit tests: the contract's fixtures, lenient decoding, the client header, and what the app does
# on 401, 426 and offline (AppModel against MockWebServer). No emulator needed.
./gradlew :app:testDebugUnitTest

# Lint fails the build on an error (abortOnError) and checks the libraries too (checkDependencies).
# Keep it at "No issues found": fix warnings rather than baseline them.
./gradlew :app:lintDebug

# A release build (R8 on, unsigned until signing is set up).
./gradlew :app:assembleRelease

# UI tests sign in for real on an emulator, against a dev server with the demo team and Resend
# blanked, as above. They grant the local network permission themselves.
~/Library/Android/sdk/emulator/emulator -avd BenchTalk_Test_API_37 -no-window -no-audio -no-boot-anim -no-snapshot &
adb reverse tcp:5174 tcp:5174
./gradlew :app:connectedDebugAndroidTest -Pbenchtalk.apiBase=http://localhost:5174
```

The coach test needs a game ahead: the demo seed (`scripts/demo/seed.ts`, on the worktree's own `data/dev.db`) always puts one a week out. Testing tags inside a dialog or a dropdown menu aren't resource ids to `uiautomator` (each is its own window); find those by their text there, while Compose UI tests still see the tags.

CI (`.github/workflows/android.yml`) runs the unit tests and lint on every pull request that touches `android/` or the API fixtures. The UI tests run only here, on an emulator.

The test emulator is a Pixel 9 profile on the API 37 Google APIs image with a 4 GB data partition, so it fits on a nearly full disk (the emulator refuses to start when the disk can't hold its data partition):

```sh
echo no | $ANDROID_HOME/cmdline-tools/latest/bin/avdmanager create avd -n BenchTalk_Test_API_37 \
  -k "system-images;android-37.0;google_apis;arm64-v8a" -d pixel_9
sed -i '' 's/^disk.dataPartition.size=.*/disk.dataPartition.size=4G/' ~/.android/avd/BenchTalk_Test_API_37.avd/config.ini
```

If Gradle reports "0 compatible devices" or adb commands hang, the emulator has stopped answering: stop it and boot it again.

## Where things are

| Folder | What |
|---|---|
| `app/src/main/java/app/benchtalk/android/` | `BenchTalkApplication` (builds the one `AppModel`) and `MainActivity` (edge to edge, always light) |
| `…/app/` | `AppModel` (the launch gate, sign-in and sign-out, and the one place 401 and 426 are handled) and `Settings` (what the app remembers that isn't secret) |
| `…/api/` | `ApiClient` (OkHttp, the `BenchTalk-Client` header on every call), the response models, lenient decoding (`Lenient.kt`), errors, and the token store (`KeystoreTokenStore`) |
| `…/design/` | Colours (`Palette`, generated), type (`BtType`), the theme, and the shared composables: buttons, cards, fields, chips, grounds, the lockup |
| `…/screens/` | `Root` (which screen shows), launch, welcome, sign-in and code, update required, can't connect, home, nothing here yet, and `Web.kt` (pages that stay on the web open in a Custom Tab) |
| `…/screens/family/` | The family side: `FamilyHome` (the tabs, the menu, the screens pushed over them, the notification ask), Schedule (`ScheduleModel`, `EventCard`), Messages (`MessagesModel`, `ThreadScreen`), `Safety.kt` (the terms check) |
| `…/screens/coach/` | The coach side: `CoachHome` (the five tabs, the team switcher, the screens pushed over them, coach notifications), `TeamHomeScreen`, `CoachScheduleScreen`, `StaffEventScreen` and `StaffEventForms` (the job form, Remind) |
| `…/screens/` (shared) | `AccountMenu` (both sides' menu: Settings, switching sides, legal pages, Sign out) |
| `…/screens/settings/` | Settings, Blocked people and Delete account |
| `…/push/` | `FirebasePush` (starts Firebase, the token, whether notifications are on) and `PushService` (turns a message into a notification) |
| `app/src/main/res/` | Fonts, the launcher icon and brand drawables (generated), the splash theme, backup rules |
| `app/src/test/` | Unit tests; the fixtures come from `docs/api/v1/fixtures/` (the `fixtures` system property) |
| `app/src/androidTest/` | UI tests against the demo team |
| `scripts/assets.ts` | Builds the colours, icon and brand drawables from the design system |

## Rules for the code

- **Videos go up as H.264.** A picked video that isn't H.264 (HEVC, which many phones record in their high-efficiency setting, or anything else many browsers can't play) is converted on the phone before it uploads (`feed/VideoConvert.kt`, Media3 Transformer, decided 2026-12-21), like iOS gets from its picker: H.264 and AAC in an MP4, HDR tone-mapped to SDR, at most 1080p. The tile shows its progress. If the hardware decoder fails it tries the software one; if the phone can't convert it at all, it goes up as it is. `VideoConvertTest` (androidTest) converts real HEVC clips from `src/androidTest/assets`, made with ffmpeg's `hevc_videotoolbox` (x265's clips have header bits the emulator's decoder refuses).
- **Sends happen once.** A call that messages people (Remind, and announcements to come) goes through `send(..., once = true)`, a client that never retries on a dropped connection, so a flaky network can't send it twice.
- **Contract.** Follow `docs/api/v1/README.md`. Decode leniently (`ApiJson`): unknown fields are ignored, an unknown enum value becomes `Unknown`, a list drops the items it can't read (`LossyListSerializer`), and a feature is on only when `/config` says `true`. Branch on an error's `code`, and show its `message` as is.
- **Contract tests.** `ContractTest` decodes every fixture it models; the rest are in `notModelledYet`, which may only shrink. When a screen starts using an endpoint, model its fixture and take it off the list.
- **Failures.** Calls go through `AppModel.call`, so `unauthorized` signs out and `upgrade_required` shows the update screen from any call. `invalid_credentials` is also a 401 and must not sign out. A failure to connect never signs anyone out, and a failed `/me` right after sign-in keeps the new token.
- **Feature switches.** Add a `FeatureId` when the app starts showing a catalog feature, and gate the screen on `model.isOn(...)`. In the same pull request, move its Android status in `app/utils/features.ts` to `beta` with its `since` version (CLAUDE.md, 22g).
- **The token.** Only in the Keystore-backed store, never in `Settings`, logs or backups (`allowBackup` is off and the extraction rules exclude everything).
- **Colours.** Colour names come from `docs/design-system/tokens.json` through `Palette`, chosen by `docs/design-system/color-guide.md`. Never a hex in Kotlin. After changing tokens or `brand/`, run `node android/scripts/assets.ts` from the repo root.
- **Type.** Use `BtType`: Barlow Semi Condensed for display, Geist for the rest, in `sp`, so they follow the phone's font size.
- **Tests find things by tag.** Interactive composables get a `testTag`, which doubles as the resource id (`testTagsAsResourceId`), so UI tests and `uiautomator` reach the same names.
- **Navigation.** By hand, not Navigation Compose: `FamilyHome` keeps the selected tab and a stack of screens pushed over the tabs (each with its own model, so Back returns to it as it was), and each tab's list state lives there too so switching tabs keeps the scroll. `CoachHome` does the same for the coach side, keeping its state per team (`AppModel.keep("coach-<team id>")`), so switching teams never shows another team's screens. A notification's `url` goes through `PushRoute.parse`, which opens `/family/...` paths with UUID ids on the family side and `/dashboard/team/<code>/...` on the coach side (Home, or the event page for `rsvps/<type>/<id>`), switching side or team when it has to; anything else opens on the web.
- **Versions.** `versionName` and `versionCode` in `app/build.gradle.kts` make the client header, `android/0.4.1 (5)`. The server's `minSupported` for `android` (`CLIENT_POLICIES` in `app/utils/api-client.ts`) is compared against `versionName`.
- **Dependencies.** Versions live in `gradle/libs.versions.toml`. AGP 9 builds Kotlin itself, so there's no `kotlin-android` plugin.

## Not decided yet

Placeholders until they're decided (`docs/native-app.md`, Android). Decided 2026-12-21: minimum Android 10 (API 29); Compose and the Keystore work from 24, but 29 still reaches nearly every phone families use and drops old storage and permission paths.

- **Signing**: none yet. Release builds are unsigned until a Play App Signing upload key is made.
- **Application id** `app.benchtalk.android` (decided 2026-12-21) is reserved only once the app is created in Play Console.
- **Google Play account**: an organization account (decided 2026-12-21), which needs a D-U-N-S number first.

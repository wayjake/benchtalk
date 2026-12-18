# What the App Store and Google Play require

Every rule the iOS and Android apps must meet before submission, checked against Apple's and Google's own pages on 2026-12-07. Each item says who does it and where it stands. The plan is `docs/native-app.md`; the API is `docs/api/v1/README.md`.

Status words: **Done** (built and checked), **Apps** (the iOS or Android app must do it), **Console** (a setting or form in App Store Connect or Play Console), **Jake** (a decision, text or account only you can supply).

Before a submission, `storeBlockers("ios")` (or `"android"`) in `app/utils/features.ts` must return nothing: it lists the features marked `storeRequired` that aren't in a build yet.

## The ones most likely to sink a review

1. **Account deletion inside the app**, plus a web page for Google. Server done; apps to build.
2. **Report, block and a filter** wherever people post (chat, feed, comments), and **terms accepted before posting**. Server done; apps to build.
3. **A privacy policy URL, and a support URL with real contact details.** Published 2026-12-18 at `/privacy` and `/support` (with `/terms` and `/child-safety`). Neither store accepts an app without them.
4. **Review sign-ins that use a password and never expire.** Reviewers can't receive the emailed code. Needs accounts on production.
5. **Android targets API 36**, and a new personal Play account must first run a **closed test: 12 testers for 14 days in a row**.

## Server (this repo)

| Rule | Source | Status |
|---|---|---|
| Delete the account and its personal data, including shared photos, videos and posts. Not deactivation. | Apple 5.1.1(v) and [Offering account deletion](https://developer.apple.com/support/offering-account-deletion-in-your-app/); [Google Play: account deletion](https://support.google.com/googleplay/android-developer/answer/13327111) | **Done.** `utils/account-delete.server.ts`: the account is scrubbed in place (the row stays for messages and the ledger), feed posts and their files go, owned teams pass to the next coach or are archived. API `GET/POST /api/v1/account/delete`. |
| A web page to delete the account without the app, naming the app as on the listing | Google answer/13327111 | **Done.** `/delete-account` (sign in, type DELETE). Also linked from Account settings on the web. |
| Say what's kept and why (money records) | Apple support page; Google answer/10144311 | **Done** on `/delete-account`. The privacy policy says it too. |
| Report content and people, with timely responses | Apple 1.2; [Google Play UGC](https://support.google.com/googleplay/android-developer/answer/9876937) | **Done.** `POST /api/v1/reports`. Staff get a push and a Reports page (`/dashboard/team/<code>/reports`); BenchTalk gets an email at `REPORTS_EMAIL` (support@benchtalk.app on production, set 2026-12-18). A report about a staff member is left to BenchTalk. |
| Block abusive users | Apple 1.2; Google UGC ("in-app functionality for blocking users" for one-on-one features) | **Done.** `GET/POST /api/v1/blocks`. Hides their messages, posts and comments from the blocker and stops their pushes; no new private thread or group across a block. |
| Filter objectionable material before it's posted | Apple 1.2 | **Done.** `isObjectionable` in `utils/moderation.ts` refuses slurs and sexually explicit words in messages, captions and comments. Ordinary swearing passes. |
| Terms accepted before anyone posts | Google UGC ("accept the app's terms of use… before users can create or upload UGC") | **Done** on the server: `terms` in `/me`, `POST /api/v1/terms`. Needs `/terms` published (Jake). |
| Privacy policy: public HTML, no sign-in, not a PDF, covering what's collected, who it's shared with, retention and deletion | Apple 5.1.1(i); Google answer/10144311 | **Done** 2026-12-18: `/privacy` (`app/routes/privacy.tsx`). |
| Support page with contact details (address, email, phone where local law requires) | Apple 1.5 and the App Store Connect Support URL field | **Done** 2026-12-18: `/support`, with the company's email and postal address (no phone). |
| Push isn't required, and doesn't carry sensitive content | Apple 4.5.4 | Push is optional everywhere. Message text appears in chat pushes: consider a "hide previews" setting before launch. |
| Review accounts on production, password sign-in, never expiring, with data to see | Apple 2.1(a) and the App Review sign-in field; Google "App access" | **Jake.** Needs a yes to write to production: a coach and a parent on a demo team. |
| Links the apps show | Both stores (privacy policy inside the app) | **Done.** `/api/v1/config` returns `links` (privacy, terms, support, deleteAccount). |

## iOS app

| Rule | Source | Status |
|---|---|---|
| Delete account in account settings, easy to find; a confirmation step is fine, extra hurdles aren't | Apple 5.1.1(v) | **Apps** (`account.delete`) |
| Report and block on every message, post, comment and person; offer to block after a report | Apple 1.2 | **Apps** (`messages.report-block`) |
| Ask to agree to the terms before the first post, again when `terms.version` changes | Google UGC (same server for both apps) | **Apps** (`account.terms`) |
| Privacy policy link inside the app | Apple 5.1.1(i) | **Apps** (`account.legal`) |
| Privacy manifest `PrivacyInfo.xcprivacy`: declare `NSPrivacyAccessedAPICategoryUserDefaults` (reason `CA92.1`) for `@AppStorage`/UserDefaults, any file timestamp, boot time or disk space use (SDKs too), the data collected, `NSPrivacyTracking` false | [Required reason APIs](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api) | **iOS: done 2026-12-10** (`ios/BenchTalk/Resources/PrivacyInfo.xcprivacy`: UserDefaults `CA92.1`, file timestamp `C617.1`). Android has no equivalent. App Store Connect refuses uploads without it. |
| Build with Xcode 26 and the iOS 26 SDK; deployment target iOS 13 or later | [Upcoming requirements](https://developer.apple.com/news/upcoming-requirements/) | **Apps.** Needs Xcode installed on this Mac. |
| Photos through PhotosPicker (no full library access); clear purpose strings for camera and photos | Apple 5.1.1(ii), (iii) | **Apps** |
| Ask for push in context, and work fully if it's denied | Apple 4.5.4 | **Apps** |
| No "for kids" words in the name, subtitle, icon, screenshots or description; not in the Kids category | Apple 2.3.8, 5.1.4, 1.3 | **Console** |
| Sign in with Apple isn't required (email and password or code only) | Apple 4.8 | Nothing to do, unless a social login is added. |
| Venmo and Zelle links for real-world team costs aren't in-app purchase | Apple 3.1.3(e) | Explain in the review notes. Ship the US storefront first. |

## Android app

| Rule | Source | Status |
|---|---|---|
| Target API 36 (Android 16); required for new apps since Aug 31, 2026 | [Target API](https://support.google.com/googleplay/android-developer/answer/11926878) | **Apps** |
| Edge to edge (no opt-out at API 36), predictive back, no orientation lock on tablets | [Android 16 behavior changes](https://developer.android.com/about/versions/16/behavior-changes-16) | **Apps** |
| Ask for `POST_NOTIFICATIONS` at runtime, in context; work if denied | [Notification permission](https://developer.android.com/develop/ui/views/notifications/notification-permission) | **Apps** |
| Photo Picker; never declare `READ_MEDIA_IMAGES`/`READ_MEDIA_VIDEO` (check the merged manifest, libraries add them) | [Photo and video permissions](https://support.google.com/googleplay/android-developer/answer/14115180) | **Apps** |
| Delete account in the app; report, block, terms; privacy policy inside the app | Google answer/10144311, answer/9876937 | **Apps** (same catalog features as iOS) |
| 16 KB page sizes (pure Kotlin is fine; check native SDKs); updates blocked without it from Feb 1, 2027 | [Page sizes](https://developer.android.com/guide/practices/page-sizes) | **Apps** |
| R8 shrinking and obfuscation on (Play wants 25% from Feb 2027); Credential Manager restore credentials for sign-in (Apr 2027) | [Upcoming requirements](https://support.google.com/googleplay/android-developer/answer/17492799) | **Apps**, plan for it |
| Venmo and Zelle are peer-to-peer and real-world payments, outside Play Billing | [Payments](https://support.google.com/googleplay/android-developer/answer/9858738) | Nothing to do |

## App Store Connect and Play Console

- **Both:** privacy policy URL, support URL, review sign-ins (coach and parent, password), content rating questionnaire, screenshots of the app in use (not the sign-in screen).
- **Apple:**
  - **App Privacy answers.** Name, email, photos or videos, emails or text messages (in-app chat), other user content, user ID and crash data; all linked to the user, no tracking. Payment info isn't collected: Venmo and Zelle happen outside the app.
  - **The 2025 age rating questionnaire**, including "Messaging and Chat" and "User-Generated Content". It's due for every app by Jan 12, 2027.
  - **Trader status** for EU distribution.
- **Google:**
  - **Target audience:** adults only. Choosing children brings in the Families Policy.
  - **Category Sports, not Social.** Social apps fall under the Child Safety Standards policy, which needs a published CSAE standards page and a child safety contact. Publishing one anyway is cheap, given kids' photos are in the feed.
  - **Data safety form**, with the deletion web link (`/delete-account`).
  - **Declarations:** ads (none), financial features (required for every app, even without any), and trader status.
  - **Store listing:** a feature graphic (1024×500) and at least two screenshots.
- **Google account type:** a personal developer account made after Nov 13, 2023 needs the closed test (12 testers, 14 days) before production. An organization account (needs a D-U-N-S number) skips it. **Jake** to decide.
- **Developer verification (Google):** apps must come from verified developers. It's already enforced in four countries, and goes global in 2027. Play developers are registered automatically once verified.

## Not relevant here

Sign in with Apple; in-app purchase and Play Billing; the Kids category; location permissions (unless location sharing is added); Google's age-restricted content policy.

## Open legal questions

These are for a lawyer, not code:
- Whether coaches and parents entering kids' names and photos makes BenchTalk subject to COPPA. Apple 5.1.4(b) covers data "from a minor"; adults enter it here.
- Whether Utah's and Louisiana's app store age laws require calling Apple's Declared Age Range API.

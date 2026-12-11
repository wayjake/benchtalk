// Universal Links: which web links open the iPhone app instead of Safari.
// Pure, unit tested (universal-links.test.ts).
//
// iOS reads this file from https://www.benchtalk.app/.well-known/apple-app-site-association
// (through Apple's CDN) when the app is installed or updated, so a path added here
// reaches phones only after the server is live and the app is updated. Claim a path
// only once the app has a screen for it: a claimed link never opens in Safari for
// someone with the app. The app's side is `applinks:www.benchtalk.app` in
// ios/project.yml and `InviteLink` in the app.

/** Team id and bundle id, as signed into the app ("application-identifier"). */
export const IOS_APP_ID = "8W22FWVP3D.app.benchtalk.ios";

/**
 * Paths the app opens. `/join/<code>`: a family's invite (auth.join-invite).
 * `/app/sign-in/<token>`: a sign-in link asked for in the app (auth.email-link);
 * the web's own sign-in links (/user/magic-link) stay unclaimed, so they always
 * open the browser they were asked for in.
 */
export const APP_LINK_PATHS = ["/join/*", "/app/sign-in/*"] as const;

export function appSiteAssociation() {
  return {
    applinks: {
      details: [
        {
          appIDs: [IOS_APP_ID],
          components: APP_LINK_PATHS.map((path) => ({ "/": path })),
        },
      ],
    },
  };
}

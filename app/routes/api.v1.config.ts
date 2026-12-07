import { CLIENT_POLICIES, API_VERSION, clientStatus } from "~/utils/api-client";
import { featuresFor, parseFeaturesOff } from "~/utils/features";
import { apiRoute } from "~/utils/api.server";

// GET /api/v1/config: what this app version may do. No sign-in. The app calls
// it on launch and when it comes back to the foreground: an update screen when
// client.status is update_required, a gentle prompt for update_available, and
// only the features switched on here (utils/features.ts).
export const loader = apiRoute(
  "config",
  async ({ request, client }) => {
    const policy = CLIENT_POLICIES[client.platform];
    const off = parseFeaturesOff(process.env.NATIVE_FEATURES_OFF, client.platform);
    return Response.json({
      api: { version: API_VERSION, supported: [API_VERSION] },
      client: {
        platform: client.platform,
        version: client.version,
        status: clientStatus(client, policy),
        minSupported: policy.minSupported,
        latest: policy.latest,
        storeUrl: policy.storeUrl,
      },
      features: featuresFor(client.platform, client.version, off),
      // Added 2026-12-07. Pages the app links to, which both stores require
      // inside the app: the privacy policy, terms, support and contact, and
      // account deletion on the web (Google Play's web link)
      links: links(request),
    });
  },
  { allowOutdated: true }
);

function links(request: Request) {
  const origin = process.env.APP_URL?.replace(/\/$/, "") || new URL(request.url).origin;
  return {
    privacy: `${origin}/privacy`,
    terms: `${origin}/terms`,
    support: `${origin}/support`,
    deleteAccount: `${origin}/delete-account`,
  };
}

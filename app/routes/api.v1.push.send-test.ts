import { apiError, apiRoute, postOnly, requireApiUser } from "~/utils/api.server";
import { canPushApp, sendDeviceTestPush } from "~/utils/push.server";

// POST /api/v1/push/test -> 200 { sent, failed: [{ status, reason }] }.
// "Send a test notification" in Settings: one push to this phone only, with
// Apple's or Google's answer, so a tester can see whether push works on their
// build. 409 conflict when this phone has no token yet; 503 when the server
// has no key for this platform (APNs for iOS, FCM for Android: a preview
// deploy, or a dev server without one).
export const loader = postOnly("push.test");

export const action = apiRoute("push.test", async ({ request, client }) => {
  const user = await requireApiUser(request, client);
  if (!canPushApp(client.platform)) {
    return Response.json({ error: { code: "server_error", message: "This server can't send notifications to the app." } }, { status: 503 });
  }
  const result = await sendDeviceTestPush(user.sessionId, {
    title: "BenchTalk",
    body: "Notifications work on this phone.",
    url: "/family",
    tag: "test",
  });
  if (!result) return apiError(409, "conflict", "Turn on notifications for BenchTalk first.");
  return Response.json({ sent: result.sent, failed: result.failed.map((f) => ({ status: f.status, reason: f.reason })) });
});

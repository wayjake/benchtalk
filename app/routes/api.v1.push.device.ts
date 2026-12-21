import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiUser } from "~/utils/api.server";
import { isApnsToken } from "~/utils/apns";
import { isFcmToken } from "~/utils/fcm";
import { deleteDeviceToken, saveDeviceToken } from "~/utils/push.server";

// PUT /api/v1/push/device { token, environment } -> 204. This phone's push
// token, sent on every launch once notifications are allowed (the OS can
// change it). Tied to this sign-in: Sign out, a password reset or an expired
// token stop its pushes.
// - iOS: the APNs token as hex. environment: "sandbox" for apps built by
//   Xcode, "production" for TestFlight and the App Store.
// - Android: the FCM registration token. environment is optional and always
//   stored as "production" (FCM has one host).
// DELETE /api/v1/push/device { token } -> 204, when notifications are turned off.
export const loader = apiRoute("push.device", async () => apiError(405, "method_not_allowed", "Use PUT or DELETE."), { allowOutdated: true });

const Save = z.object({ token: z.string().max(4096), environment: z.enum(["sandbox", "production"]).optional() });
const Forget = z.object({ token: z.string().max(4096) });

export const action = apiRoute("push.device.set", async ({ request, client }) => {
  if (request.method !== "PUT" && request.method !== "DELETE") return apiError(405, "method_not_allowed", "Use PUT or DELETE.");
  const user = await requireApiUser(request, client);
  if (request.method === "DELETE") {
    const { token } = await readBody(request, Forget);
    await deleteDeviceToken(user.id, token);
    return new Response(null, { status: 204 });
  }
  const { token, environment } = await readBody(request, Save);
  if (client.platform === "ios") {
    if (!environment) return apiError(400, "bad_request", "Say which APNs environment this build uses.");
    if (!isApnsToken(token)) return apiError(400, "bad_request", "That isn't a push token.");
    await saveDeviceToken(user.id, user.sessionId, client.platform, token, environment);
    return new Response(null, { status: 204 });
  }
  if (client.platform === "android") {
    if (!isFcmToken(token)) return apiError(400, "bad_request", "That isn't a push token.");
    await saveDeviceToken(user.id, user.sessionId, client.platform, token, "production");
    return new Response(null, { status: 204 });
  }
  return apiError(400, "bad_request", "Push for this platform isn't ready yet.");
});

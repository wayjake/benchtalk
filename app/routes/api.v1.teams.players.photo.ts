import { z } from "zod";
import { apiError, apiRoute, postOnly, readBody, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { presignUploads } from "~/utils/upload-proxy.server";

// POST /api/v1/teams/:teamId/players/photo { name, size, type } -> 201 { upload }
// Where to send a player's photo: one 320px square JPEG, made on the phone (as
// the web's uploader makes it). The app sends the file to `upload.url` itself
// (multipart, the file in `upload.field`); the file host answers with the
// photo's `ufsUrl`, which goes in `photoUrl` when the player is saved.
// Staff only (404 otherwise); 400 for anything but a photo up to 4 MB.
const Body = z.object({
  name: z.string().trim().min(1).max(200),
  size: z.number().int().min(1),
  type: z.string().regex(/^image\/[A-Za-z0-9.+-]+$/),
});

export const loader = postOnly("teams.players.photo");

export const action = apiRoute("teams.players.photo", async ({ request, params, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  await requireApiStaff(user.id, params.teamId);
  const file = await readBody(request, Body);
  if (file.size > 4 * 1024 * 1024) return apiError(400, "bad_request", "That photo is too big. It can be up to 4 MB.");
  // UploadThing's playerImage route checks the token again in its middleware
  const result = await presignUploads(request, client.platform, "playerImage", undefined, [file]);
  if (!("uploads" in result)) {
    return result.status === 403
      ? apiError(403, "forbidden", "Only team staff can add player photos.")
      : apiError(400, "bad_request", "That photo couldn't be uploaded. Try again.");
  }
  return Response.json({ upload: result.uploads[0] }, { status: 201 });
});

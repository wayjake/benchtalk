import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiUser } from "~/utils/api.server";
import { feedRole } from "~/utils/feed.server";
import { MAX_FILES } from "~/utils/feed";
import { parseId } from "~/utils/ids";
import { presignUploads } from "~/utils/upload-proxy.server";
import { uploadErrorMessage } from "~/utils/feed-json";

// POST /api/v1/feed/uploads { teamId, files: [{ name, size, type }] } -> 201
// { uploads: [{ key, url, method, field, headers }] }, in the order asked.
// The app sends each file to its url itself (multipart, the file in `field`),
// so the bytes never pass through this server; once UploadThing has it, the
// file waits as the caller's draft, and POST /feed/posts names it by key.
// Each picked photo or video is one file here, plus its two smaller copies.
const File = z.object({
  name: z.string().trim().min(1).max(200),
  size: z.number().int().min(1),
  type: z.string().regex(/^(image|video)\/[A-Za-z0-9.+-]+$/, "Only photos and videos can be posted."),
});
const Body = z.object({
  teamId: z.string(),
  files: z.array(File).min(1).max(MAX_FILES * 3),
});

export const loader = apiRoute("feed.uploads", async () => apiError(405, "method_not_allowed", "Use POST."), { allowOutdated: true });

export const action = apiRoute("feed.uploads", async ({ request, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  const b = await readBody(request, Body);
  const teamId = parseId(b.teamId);
  if (!teamId || !(await feedRole(user.id, teamId))) return apiError(403, "forbidden", "You're not on that team.");

  // UploadThing's own route, as the web's uploader calls it; its middleware
  // reads the same token and checks the team again
  const result = await presignUploads(request, client.platform, "feedMedia", { teamId }, b.files);
  if (!("uploads" in result)) {
    const status = result.status === 403 ? 403 : 400;
    return apiError(status, status === 403 ? "forbidden" : "bad_request", uploadErrorMessage(result.status, result.message));
  }
  return Response.json(
    { uploads: result.uploads },
    { status: 201 }
  );
});

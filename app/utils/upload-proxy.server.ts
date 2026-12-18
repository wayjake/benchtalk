// Upload addresses for the apps: asks UploadThing's own route (as the web's
// uploader does) for one presigned address per file, passing the app's token
// on so the route's middleware checks the caller itself. The app then sends
// each file straight to the file host, so the bytes never pass through here.
// Used by POST /api/v1/feed/uploads and POST /api/v1/teams/:teamId/players/photo.

import { uploadthingHandler } from "~/server/uploadthing-handler.server";

export type UploadFileIn = { name: string; size: number; type: string };

export type UploadTarget = { key: string; url: string; method: "PUT"; field: "file"; headers: Record<string, string> };

/** The targets in the order asked, or UploadThing's refusal (its status and message) */
export async function presignUploads(
  request: Request,
  platform: string,
  slug: string,
  input: Record<string, unknown> | undefined,
  files: UploadFileIn[]
): Promise<{ uploads: UploadTarget[] } | { status: number; message: string | undefined }> {
  const url = new URL("/api/uploadthing", request.url);
  url.searchParams.set("actionType", "upload");
  url.searchParams.set("slug", slug);
  const headers = new Headers({
    "Content-Type": "application/json",
    Authorization: request.headers.get("Authorization") ?? "",
    "x-uploadthing-package": `benchtalk-${platform}`,
  });
  // UploadThing builds its callback address (where it says a file arrived)
  // from these, not from the URL: without them it calls http://localhost
  for (const name of ["host", "x-forwarded-host", "x-forwarded-proto"]) {
    const value = request.headers.get(name);
    if (value) headers.set(name, value);
  }
  if (!headers.get("host")) headers.set("host", url.host);
  const res = await uploadthingHandler.action({
    request: new Request(url, {
      method: "POST",
      headers,
      body: JSON.stringify({
        files: files.map((f) => ({ name: f.name, size: f.size, type: f.type, lastModified: Date.now() })),
        ...(input ? { input } : {}),
      }),
    }),
    params: {},
    context: {},
  } as Parameters<typeof uploadthingHandler.action>[0]);

  if (!res.ok) {
    const detail = (await res.json().catch(() => null)) as { message?: string } | null;
    return { status: res.status, message: detail?.message };
  }
  const presigned = (await res.json()) as { url: string; key: string }[];
  const version = res.headers.get("x-uploadthing-version");
  return {
    uploads: presigned.map((p) => ({
      key: p.key,
      url: p.url,
      method: "PUT",
      field: "file",
      headers: { Range: "bytes=0-", ...(version ? { "x-uploadthing-version": version } : {}) },
    })),
  };
}

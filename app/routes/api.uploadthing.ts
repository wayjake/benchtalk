import { uploadthingHandler } from "~/server/uploadthing-handler.server";

// UploadThing's endpoint: presigned upload URLs for the web's uploader, and
// UploadThing's callbacks once a file has arrived (app/server/uploadthing.ts).
// Named exports, not destructured: the build strips loader and action by name.
const { loader, action } = uploadthingHandler;
export { loader, action };

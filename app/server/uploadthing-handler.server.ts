import { createRouteHandler } from "uploadthing/remix";
import { uploadRouter } from "~/server/uploadthing";

// The UploadThing route handler. /api/uploadthing serves it to the web's
// uploader; POST /api/v1/feed/uploads calls it for the apps.
export const uploadthingHandler = createRouteHandler({
  router: uploadRouter,
  config: {
    token: process.env.UPLOADTHING_TOKEN,
  },
});

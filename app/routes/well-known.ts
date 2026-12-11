import type { Route } from "./+types/well-known";
import { appSiteAssociation } from "~/utils/universal-links";

// /.well-known/*. The iPhone app's Universal Links file is the only one with
// content; everything else (Chrome DevTools and other probes) gets an empty 204.
export async function loader({ params }: Route.LoaderArgs) {
  if (params["*"] === "apple-app-site-association") {
    // Apple's CDN fetches this from www.benchtalk.app: JSON, 200, no redirect
    return Response.json(appSiteAssociation(), {
      headers: { "Cache-Control": "public, max-age=3600" },
    });
  }
  return new Response(null, { status: 204 });
}

import { apiError, apiRoute } from "~/utils/api.server";

// Anything under /api/v1 that isn't a route: JSON 404, never the web's error page
const notFound = apiRoute("not-found", async () => apiError(404, "not_found", "No such endpoint."), { allowOutdated: true });
export const loader = notFound;
export const action = notFound;

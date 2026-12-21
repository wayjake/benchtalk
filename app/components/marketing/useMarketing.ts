import { useRouteLoaderData } from "react-router";
import type { loader } from "~/routes/marketing";

// For pages under the marketing layout (routes/marketing.tsx): whether someone's signed in,
// and where "Start free" goes for them.
export function useMarketing() {
  const layout = useRouteLoaderData<typeof loader>("routes/marketing");
  const signedIn = layout?.signedIn ?? false;
  return { signedIn, startHref: signedIn ? "/dashboard" : "/start" };
}

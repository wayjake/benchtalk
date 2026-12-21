import type { Route } from "./+types/marketing";
import { data, Outlet } from "react-router";
import { getUser } from "~/utils/auth.server";
import { MarketingNav } from "~/components/marketing/MarketingNav";
import { MarketingFooter } from "~/components/marketing/MarketingFooter";

// The marketing site's shell: the floating nav, the page, the footer. Pages under it start
// their first section below the nav themselves (NAV_HEIGHT), so a hero can run under it.
export async function loader({ request }: Route.LoaderArgs) {
  const user = await getUser(request, false); // Don't redirect if not logged in
  return data({ signedIn: !!user });
}

export default function MarketingLayout({ loaderData }: Route.ComponentProps) {
  const { signedIn } = loaderData;
  return (
    <div className="min-h-dvh bg-canvas text-ink">
      {/* Outside the page container: containment would pin a fixed bar to the container */}
      <MarketingNav signedIn={signedIn} />
      {/* `page` is the container the sections size against (cqw units, marketing.css) */}
      <div className="@container/page overflow-x-clip">
        <main>
          <Outlet />
        </main>
        <MarketingFooter signedIn={signedIn} />
      </div>
    </div>
  );
}


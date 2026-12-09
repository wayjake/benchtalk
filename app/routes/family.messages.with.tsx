import type { Route } from "./+types/family.messages.with";
import { redirect } from "react-router";
import { requireParent } from "~/utils/family.server";
import { teamIdFromCode } from "~/utils/team-access.server";
import { parseId } from "~/utils/ids";
import { openStaffThread } from "~/utils/conversation-api.server";

// Opens the family's private thread with one staff member, making it the
// first time. Linked from the Messages list for staff they haven't written to.
// The rules are shared with the apps' POST /api/v1/family/conversations.
export async function loader({ request, params }: Route.LoaderArgs) {
  const { user, teamIds } = await requireParent(request);
  const opened = await openStaffThread(user.id, teamIds, await teamIdFromCode(params.teamCode), parseId(params.staffId));
  if ("error" in opened) {
    // Across a block (either way), no new private thread: back to the list
    if (opened.error === "blocked") return redirect("/family/messages");
    throw new Response("Not found", { status: 404 });
  }
  return redirect(`/family/messages/${opened.conversation.id}`);
}

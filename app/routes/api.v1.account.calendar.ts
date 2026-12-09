import { apiRoute, postOnly, requireApiUser } from "~/utils/api.server";
import { accountJson } from "~/utils/account-api.server";
import { resetCalendarToken } from "~/utils/calendar-feed.server";

// POST /api/v1/account/calendar/reset -> the account, as GET /api/v1/account,
// with new calendar links. The old link stops working at once, so calendars
// subscribed to it must be added again (the web's Reset link).
export const loader = postOnly("account.calendar");

export const action = apiRoute("account.calendar.reset", async ({ request, client }) => {
  const user = await requireApiUser(request, client);
  await resetCalendarToken(user.id);
  return Response.json(await accountJson(request, user.id));
});

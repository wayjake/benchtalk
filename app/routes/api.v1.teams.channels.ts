import { z } from "zod";
import { apiError, apiRoute, readBody, requireApiStaff, requireApiUser } from "~/utils/api.server";
import { createChannel } from "~/utils/channels.server";
import { audienceOptions, MAX_CHANNEL_NAME, MAX_CHANNEL_TOPIC } from "~/utils/channels";
import { channelAudiencesJson } from "~/utils/conversation-json";
import { teamKindOf } from "~/utils/team-words";

// GET  /api/v1/teams/:teamId/channels -> 200 { audiences, limits }
//      What the New channel form needs: the four kinds of channel in the
//      web's words (`picks` when it's made of people you pick, `familiesOnly`
//      for staff plus picked families) and the name and topic limits. Pick
//      people from GET /teams/:teamId/people.
// POST /api/v1/teams/:teamId/channels { name, topic?, audience, staffOnlyPosts, keys } -> 201 { id }
//      Makes the channel, as the web's New channel: a private one always has
//      you in it. A refusal (no name, a name in use, someone picked who left)
//      is 400 with a message to show. Staff only (404 otherwise).
export const loader = apiRoute("teams.channels", async ({ request, params, client }) => {
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  return Response.json({
    audiences: channelAudiencesJson(audienceOptions(teamKindOf(team.kind))),
    limits: { name: MAX_CHANNEL_NAME, topic: MAX_CHANNEL_TOPIC },
  });
});

const Body = z.object({
  name: z.string().max(200),
  topic: z.string().max(500).optional(),
  audience: z.enum(["everyone", "staff", "families", "private"]),
  staffOnlyPosts: z.boolean(),
  keys: z.array(z.string().max(80)).max(200).default([]),
});

export const action = apiRoute("teams.channels.create", async ({ request, params, client }) => {
  if (request.method !== "POST") return apiError(405, "method_not_allowed", "Use POST.");
  const user = await requireApiUser(request, client);
  const { team } = await requireApiStaff(user.id, params.teamId);
  const b = await readBody(request, Body);
  const result = await createChannel(team.id, { id: user.id, side: "coach" }, { name: b.name, topic: b.topic ?? "", audience: b.audience, staffOnlyPosts: b.staffOnlyPosts, keys: b.keys });
  if ("error" in result) return apiError(400, "bad_request", result.error);
  return Response.json({ id: result.conversationId }, { status: 201 });
});

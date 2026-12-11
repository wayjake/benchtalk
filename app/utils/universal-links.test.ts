import { test } from "node:test";
import assert from "node:assert/strict";
import { appSiteAssociation, IOS_APP_ID } from "./universal-links.ts";
import { wrongAccountForInvite } from "./family-invite.ts";

test("the association names the signed app and claims only invites and the app's own sign-in links", () => {
  const file = appSiteAssociation();
  assert.equal(IOS_APP_ID, "8W22FWVP3D.app.benchtalk.ios");
  assert.deepEqual(file.applinks.details, [{ appIDs: [IOS_APP_ID], components: [{ "/": "/join/*" }, { "/": "/app/sign-in/*" }] }]);
});

test("an adult team's invite only goes to the invited email; a youth team's to anyone", () => {
  assert.equal(wrongAccountForInvite("adult", "pat@example.com", "Pat@Example.com "), false);
  assert.equal(wrongAccountForInvite("adult", "pat@example.com", "sam@example.com"), true);
  assert.equal(wrongAccountForInvite("youth", "pat@example.com", "sam@example.com"), false);
});

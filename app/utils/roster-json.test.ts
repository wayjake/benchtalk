import { test } from "node:test";
import assert from "node:assert/strict";
import { checkPositions, isUploadedPhotoUrl, playerFormJson, playerPositions, positionGroups, rosterJson, type RosterPlayerRow } from "./roster-json.ts";

const origin = "https://benchtalk.app";
const today = "2026-12-17"; // a Thursday

const row = (over: Partial<RosterPlayerRow>): RosterPlayerRow => ({
  id: "p1",
  name: "Mia Kim",
  jerseyNumber: 7,
  description: null,
  profilePicture: null,
  preferredPositions: null,
  guestUntil: null,
  ...over,
});

const POSITIONS = [
  { abbreviation: "GK", fullName: "Goalkeeper", category: "goalkeeper" },
  { abbreviation: "LB", fullName: "Left Back", category: "defender" },
  { abbreviation: "RB", fullName: "Right Back", category: "defender" },
  { abbreviation: "ST", fullName: "Striker", category: "forward" },
];

test("rosterJson lists current players by name and past guests apart", () => {
  const out = rosterJson(
    [
      row({ id: "a", name: "Zoe Park" }),
      row({ id: "b", name: "Ava Lopez", guestUntil: "2026-12-21" }),
      row({ id: "c", name: "Leo Chen", guestUntil: "2026-12-10" }),
      row({ id: "d", name: "Ben Ito", guestUntil: today }),
    ],
    { today, origin, adult: false, importPath: "/dashboard/team/abc2345/roster" }
  );
  assert.deepEqual(out.players.map((p) => p.name), ["Ava Lopez", "Ben Ito", "Zoe Park"]);
  assert.deepEqual(out.pastGuests.map((p) => p.name), ["Leo Chen"]);
  assert.equal(out.players[0].guestLabel, "Guest until Mon, Dec 21");
  assert.equal(out.players[1].guestLabel, "Guest, last day today");
  assert.equal(out.players[2].guestLabel, null);
  assert.equal(out.pastGuests[0].guestLabel, "Guest, ended Dec 10");
  assert.match(out.words.pastGuests, /Their families/);
  assert.match(rosterJson([], { today, origin, adult: true, importPath: "" }).words.pastGuests, /^They no longer/);
});

test("photos come back as absolute addresses, old local ones too", () => {
  const out = rosterJson(
    [
      row({ id: "a", name: "A", profilePicture: "https://x1.ufs.sh/f/key1" }),
      row({ id: "b", name: "B", profilePicture: "/demo/mia.jpg" }),
      row({ id: "c", name: "C", profilePicture: "old.png" }),
    ],
    { today, origin, adult: false, importPath: "" }
  );
  assert.deepEqual(out.players.map((p) => p.photoUrl), [
    "https://x1.ufs.sh/f/key1",
    "https://benchtalk.app/demo/mia.jpg",
    "https://benchtalk.app/images/players/old.png",
  ]);
});

test("playerPositions reads the stored JSON and shrugs off anything else", () => {
  assert.deepEqual(playerPositions('["GK","ST"]'), ["GK", "ST"]);
  assert.deepEqual(playerPositions(null), []);
  assert.deepEqual(playerPositions("GK"), []);
  assert.deepEqual(playerPositions('{"a":1}'), []);
  assert.deepEqual(playerPositions('["GK",3]'), ["GK"]);
});

test("positionGroups keeps the table's order and names the groups", () => {
  assert.deepEqual(positionGroups(POSITIONS), [
    { label: "Goalkeepers", positions: [{ abbreviation: "GK", name: "Goalkeeper" }] },
    { label: "Defenders", positions: [{ abbreviation: "LB", name: "Left Back" }, { abbreviation: "RB", name: "Right Back" }] },
    { label: "Forwards", positions: [{ abbreviation: "ST", name: "Striker" }] },
  ]);
});

test("checkPositions keeps the format's positions once, in its order", () => {
  assert.deepEqual(checkPositions(["ST", "GK", "ST"], POSITIONS), { positions: ["GK", "ST"] });
  assert.deepEqual(checkPositions([], POSITIONS), { positions: [] });
  assert.deepEqual(checkPositions(["CAM"], POSITIONS), { error: "CAM isn't a position in this team's format." });
});

test("isUploadedPhotoUrl takes only UploadThing file addresses", () => {
  assert.equal(isUploadedPhotoUrl("https://mdr9zo24ov.ufs.sh/f/5uPyib189jMl"), true);
  assert.equal(isUploadedPhotoUrl("https://utfs.io/f/5uPyib189jMl"), true);
  assert.equal(isUploadedPhotoUrl("http://mdr9zo24ov.ufs.sh/f/abc"), false);
  assert.equal(isUploadedPhotoUrl("https://evil.example/f/abc"), false);
  assert.equal(isUploadedPhotoUrl("https://ufs.sh.evil.example/f/abc"), false);
  assert.equal(isUploadedPhotoUrl("https://x.ufs.sh/a/abc"), false);
  assert.equal(isUploadedPhotoUrl("https://x.ufs.sh/f/"), false);
  assert.equal(isUploadedPhotoUrl("https://user:pw@x.ufs.sh/f/abc"), false);
  assert.equal(isUploadedPhotoUrl("javascript:alert(1)"), false);
  assert.equal(isUploadedPhotoUrl("not a url"), false);
});

test("playerFormJson for a new player has choices and no player", () => {
  const out = playerFormJson({ player: null, positions: POSITIONS, adult: false, today, origin });
  assert.equal(out.player, null);
  assert.equal(out.suggestedGuestUntil, "2026-12-20");
  assert.equal(out.positionGroups.length, 3);
  assert.equal(out.words.archived, null);
  assert.equal(out.words.endGuest, null);
  assert.match(out.words.guest, /Their family/);
});

test("playerFormJson says what a guest's End now does, and how to bring back a past one", () => {
  const guest = playerFormJson({ player: { ...row({ guestUntil: "2026-12-21" }), contacts: null }, positions: POSITIONS, adult: false, today, origin });
  assert.equal(guest.player?.guestStatus, "guest");
  assert.equal(guest.words.endGuest, "Their last day becomes Wed, Dec 16.");
  assert.equal(guest.player?.contacts, null);

  const past = playerFormJson({ player: { ...row({ guestUntil: "2026-12-10" }), contacts: null }, positions: POSITIONS, adult: true, today, origin });
  assert.equal(past.player?.guestStatus, "archived");
  assert.equal(past.words.endGuest, null);
  assert.equal(
    past.words.archived,
    "Mia was a guest until Thursday, December 10, so they no longer see the team. To bring them back, pick a new last day or turn off Guest player, then save and invite them again."
  );
  // An adult player always gets the contact fields, empty when none are saved
  assert.deepEqual(past.player?.contacts, { email: "", phone: "", emergencyName: "", emergencyPhone: "", emergencyEmail: "" });
});

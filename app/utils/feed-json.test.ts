import { test } from "node:test";
import assert from "node:assert/strict";
import { absoluteUrl, commentJson, feedPostJson, likedByLabel, postDetailJson, uploadErrorMessage, type FeedPostIn } from "./feed-json.ts";

const origin = "https://benchtalk.app";
const post: FeedPostIn = {
  id: "p1",
  teamId: "t1",
  teamName: "Riverside Rockets",
  caption: "Zoe's goal!",
  createdAt: "2026-11-28 19:30:00",
  author: { id: "lin", name: "Lin Chen", role: null },
  media: [
    { id: "m1", type: "image", url: "https://utfs.io/f/abc", displayUrl: "https://utfs.io/f/abc-1280", width: 4000, height: 3000 },
    { id: "m2", type: "video", url: "/demo/feed-video.mp4", displayUrl: "/demo/feed-video-poster.jpg", width: 800, height: 600 },
    { id: "m3", type: "image", url: "javascript:alert(1)", displayUrl: null, width: null, height: null },
  ],
  stats: { likes: 5, liked: true, comments: 2 },
  canDelete: false,
};

test("likedByLabel: first names, then how many others", () => {
  assert.equal(likedByLabel([{ name: "Jordan Kim" }]), "Jordan");
  assert.equal(likedByLabel([{ name: "Jordan Kim" }, { name: "Maria Lopez" }]), "Jordan and Maria");
  assert.equal(likedByLabel([{ name: "Jordan Kim" }, { name: "Maria Lopez" }, { name: "Sam Ortega" }]), "Jordan, Maria and 1 other");
  assert.equal(likedByLabel([{ name: "A" }, { name: "B" }, { name: "C" }, { name: "D" }]), "A, B and 2 others");
});

test("absoluteUrl keeps absolute addresses and resolves site paths only", () => {
  assert.equal(absoluteUrl("https://utfs.io/f/abc", origin), "https://utfs.io/f/abc");
  assert.equal(absoluteUrl("/demo/feed-1.jpg", "http://localhost:5174/"), "http://localhost:5174/demo/feed-1.jpg");
  assert.equal(absoluteUrl("//evil.example/x.jpg", origin), null);
  assert.equal(absoluteUrl("javascript:alert(1)", origin), null);
  assert.equal(absoluteUrl("feed-1.jpg", origin), null);
});

test("feedPostJson: absolute media, nothing unreadable, team name only with several teams", () => {
  const json = feedPostJson(post, { viewerId: "maria", origin, multipleTeams: false });
  assert.deepEqual(json.media.map((m) => [m.type, m.url, m.displayUrl]), [
    ["image", "https://utfs.io/f/abc", "https://utfs.io/f/abc-1280"],
    ["video", "https://benchtalk.app/demo/feed-video.mp4", "https://benchtalk.app/demo/feed-video-poster.jpg"],
  ]);
  assert.equal(json.teamName, null);
  assert.equal(feedPostJson(post, { viewerId: "maria", origin, multipleTeams: true }).teamName, "Riverside Rockets");
  assert.equal(json.mine, false);
  assert.equal(json.canReport, true);
  assert.deepEqual(json.stats, { likes: 5, liked: true, comments: 2 });
});

test("feedPostJson: your own post can't be reported", () => {
  const json = feedPostJson({ ...post, canDelete: true }, { viewerId: "lin", origin, multipleTeams: false });
  assert.equal(json.mine, true);
  assert.equal(json.canDelete, true);
  assert.equal(json.canReport, false);
});

test("feedPostJson sends only the listed fields", () => {
  const json = feedPostJson({ ...post, secret: "x" } as FeedPostIn, { viewerId: "maria", origin, multipleTeams: false });
  assert.deepEqual(Object.keys(json).sort(), ["author", "canDelete", "canReport", "caption", "createdAt", "id", "media", "mine", "stats", "teamId", "teamName"]);
  assert.deepEqual(Object.keys(json.author).sort(), ["id", "name", "role"]);
});

test("commentJson and postDetailJson", () => {
  const comments = [
    { id: "c1", clientId: "k1", body: "What a strike!", createdAt: "2026-11-28 19:45:00", author: { id: "jordan", name: "Jordan Kim", role: null }, canDelete: false },
    { id: "c2", clientId: "k2", body: "Textbook.", createdAt: "2026-11-28 20:10:00", author: { id: "sam", name: "Sam Ortega", role: "coach" as const }, canDelete: true },
  ];
  assert.deepEqual(commentJson(comments[1], "sam"), { ...comments[1], mine: true, canReport: false });
  const detail = postDetailJson(post, comments, [{ name: "Jordan Kim" }, { name: "Sam Ortega" }], { viewerId: "jordan", origin, multipleTeams: false });
  assert.equal(detail.likedBy, "Jordan and Sam");
  assert.deepEqual(detail.comments.map((c) => [c.id, c.mine, c.canReport]), [["c1", true, false], ["c2", false, true]]);
  assert.equal(postDetailJson(post, [], [], { viewerId: "x", origin, multipleTeams: false }).likedBy, null);
});

test("UploadThing's refusals in words for the app", () => {
  assert.equal(uploadErrorMessage(400, "Invalid config: FileSizeMismatch"), "That file is too big. Photos can be up to 32 MB and videos up to 1 GB.");
  assert.equal(uploadErrorMessage(400, "Invalid config: FileCountMismatch"), "That's too many files at once.");
  assert.equal(uploadErrorMessage(403, "Forbidden"), "You're not on that team.");
  assert.equal(uploadErrorMessage(500, undefined), "That file couldn't be uploaded. Try again.");
});

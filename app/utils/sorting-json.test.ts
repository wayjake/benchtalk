import { test } from "node:test";
import assert from "node:assert/strict";
import { emailsToSortJson, familyNotesJson, noteText, NOTE_MAX, PREVIEW_MAX, unsortedEmailJson } from "./sorting-json.ts";

const email = {
  id: "01a28697-0000-7000-8000-000000000001",
  fromEmail: "dad.work@example.com",
  fromName: "  ",
  subject: " Re: Saturday ",
  text: "We'll be late.\n\nOn Fri, Coach wrote:\n> Game at 9",
  receivedAt: "2026-12-07 21:23:25",
  authPassed: null,
  isAutoReply: false,
};

test("an email to sort shows who, what and whether to trust it, never the whole message", () => {
  const json = unsortedEmailJson(email);
  assert.deepEqual(json, {
    id: email.id,
    from: "dad.work@example.com",
    fromEmail: "dad.work@example.com",
    subject: "Re: Saturday",
    preview: "We'll be late.",
    receivedAt: "2026-12-07 21:23:25",
    verified: false,
    autoReply: false,
  });
  assert.equal(unsortedEmailJson({ ...email, fromName: "Dana Lopez", authPassed: true }).from, "Dana Lopez");
  assert.equal(unsortedEmailJson({ ...email, authPassed: true }).verified, true);
  assert.equal(unsortedEmailJson({ ...email, subject: "", text: null }).subject, null);
  assert.equal(unsortedEmailJson({ ...email, text: "x".repeat(1000) }).preview.length, PREVIEW_MAX);
});

test("families are in label order and the words follow the team's kind", () => {
  const families = [
    { email: "b@example.com", label: "Lopez (Ava)" },
    { email: "a@example.com", label: "Chen (Leo)" },
  ];
  const youth = emailsToSortJson([email], families, "youth");
  assert.deepEqual(youth.families.map((f) => f.label), ["Chen (Leo)", "Lopez (Ava)"]);
  assert.equal(youth.words.pick, "Which family?");
  assert.match(youth.words.intro, /belong to a family/);
  assert.equal(emailsToSortJson([], [], "adult").words.pick, "Which player?");
  assert.deepEqual(emailsToSortJson([], [], null).emails, []);
});

test("notes say which are yours and nothing else about the author", () => {
  const notes = [
    { id: "n2", body: "Works nights", createdAt: "2026-12-08 10:00:00", authorId: "me", authorName: "Sam" },
    { id: "n1", body: "Prefers texts", createdAt: "2026-12-07 10:00:00", authorId: "other", authorName: "Jordan" },
  ];
  const json = familyNotesJson("lopez@example.com", notes, "me", "youth");
  assert.equal(json.family, "lopez@example.com");
  assert.deepEqual(json.notes.map((n) => [n.id, n.mine]), [["n2", true], ["n1", false]]);
  assert.equal("authorId" in json.notes[0], false);
  assert.equal(json.max, NOTE_MAX);
  assert.equal(json.words.empty, "Nothing yet. Families never see these.");
  assert.equal(familyNotesJson("x", [], "me", "adult").words.empty, "Nothing yet. Players never see these.");
});

test("a note is trimmed and capped, and an empty one isn't kept", () => {
  assert.equal(noteText("  Prefers texts \n"), "Prefers texts");
  assert.equal(noteText(" \n "), null);
  assert.equal(noteText("x".repeat(NOTE_MAX + 5))?.length, NOTE_MAX);
});

import { test } from "node:test";
import assert from "node:assert/strict";

import { locate, storyProgress, subProgress } from "../story/scroll.js";

// The cover and two chapters, as their offsets measure them.
const sections = [
  { id: "cover", top: 0, height: 900 },
  { id: "one", top: 900, height: 2700 },
  { id: "two", top: 3600, height: 1800 },
];

test("finds the section under the reading line and how far through it is", () => {
  assert.deepEqual(locate(sections, 450), { index: 0, id: "cover", progress: 0.5 });
  assert.deepEqual(locate(sections, 900), { index: 1, id: "one", progress: 0 });
  assert.deepEqual(locate(sections, 2250), { index: 1, id: "one", progress: 0.5 });
  assert.deepEqual(locate(sections, 3600 + 1800 - 1), {
    index: 2,
    id: "two",
    progress: 1799 / 1800,
  });
});

test("above the first section or below the last, clamps to them", () => {
  assert.deepEqual(locate(sections, -50), { index: 0, id: "cover", progress: 0 });
  assert.deepEqual(locate(sections, 99_999), { index: 2, id: "two", progress: 1 });
  assert.equal(locate([], 10), null);
});

test("maps a stretch of a chapter's progress onto 0..1", () => {
  assert.equal(subProgress(0.2, 0.4, 0.8), 0);
  assert.ok(Math.abs(subProgress(0.6, 0.4, 0.8) - 0.5) < 1e-12);
  assert.equal(subProgress(0.95, 0.4, 0.8), 1);
});

test("says how far through the chapters the reader is, for the bar's rail", () => {
  // The cover comes before the first chapter: nothing read yet.
  assert.equal(storyProgress(locate(sections, 450), sections.length), 0);
  assert.equal(storyProgress(locate(sections, 900), sections.length), 0);
  // Halfway through the first of two chapters, then the second begun.
  assert.equal(storyProgress(locate(sections, 2250), sections.length), 0.25);
  assert.equal(storyProgress(locate(sections, 3600), sections.length), 0.5);
  assert.equal(storyProgress(locate(sections, 99_999), sections.length), 1);
  assert.equal(storyProgress(null, sections.length), 0);
  assert.equal(storyProgress({ index: 0, id: "cover", progress: 1 }, 1), 0);
});

import { test } from "node:test";
import assert from "node:assert/strict";

import { locate, subProgress } from "../story/scroll.js";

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

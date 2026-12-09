import { test } from "node:test";
import assert from "node:assert/strict";

import { cueIndexAt } from "../narration/cues.js";

// The cues of 03.mp3, as the page renders them (seconds).
const cues = [
  { start: 0.0, end: 4.9 },
  { start: 4.9, end: 12.16 },
  { start: 12.16, end: 21.22 },
  { start: 21.22, end: 24.06 },
  { start: 24.06, end: 27.43 },
];

test("finds the sentence being spoken", () => {
  assert.equal(cueIndexAt(cues, 0), 0);
  assert.equal(cueIndexAt(cues, 4.89), 0);
  assert.equal(cueIndexAt(cues, 4.9), 1);
  assert.equal(cueIndexAt(cues, 20), 2);
  assert.equal(cueIndexAt(cues, 27.43), 4);
});

test("nothing before the first sentence starts", () => {
  assert.equal(cueIndexAt([{ start: 0.7, end: 5.1 }], 0.2), -1);
  assert.equal(cueIndexAt([], 3), -1);
});

test("in a pause, the sentence just spoken stays current", () => {
  const gaps = [
    { start: 0.7, end: 5.1 },
    { start: 6.0, end: 9.0 },
  ];

  assert.equal(cueIndexAt(gaps, 5.5), 0);
  assert.equal(cueIndexAt(gaps, 60), 1);
});

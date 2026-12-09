import { test } from "node:test";
import assert from "node:assert/strict";

import { readableAngle } from "../chart/places.js";

test("letters a dimension line so it reads left to right, whichever way it runs", () => {
  assert.equal(readableAngle([0, 0], [10, 0]), 0);
  assert.equal(readableAngle([10, 0], [0, 0]), 0);
  assert.equal(readableAngle([0, 0], [10, 10]), 45);
  assert.equal(readableAngle([10, 10], [0, 0]), 45);
  assert.equal(readableAngle([0, 10], [10, 0]), -45);
});

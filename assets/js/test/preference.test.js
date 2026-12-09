import { test } from "node:test";
import assert from "node:assert/strict";

import { preferredUnits } from "../units_preference.js";

test("a reader's own choice wins", () => {
  assert.equal(preferredUnits("metric", "en-US"), "metric");
  assert.equal(preferredUnits("us", "ja-JP"), "us");
});

test("without one, US English reads US units and every other language metric", () => {
  assert.equal(preferredUnits(null, "en-US"), "us");
  assert.equal(preferredUnits(null, "en-us"), "us");
  assert.equal(preferredUnits(null, "en-GB"), "metric");
  assert.equal(preferredUnits(null, "ja"), "metric");
  assert.equal(preferredUnits(null, undefined), "metric");
});

test("a stored value that is not a choice is ignored", () => {
  assert.equal(preferredUnits("imperial", "en-US"), "us");
  assert.equal(preferredUnits("", "fr-FR"), "metric");
});

import { test } from "node:test";
import assert from "node:assert/strict";

import { ruleLabelPlace } from "../figures/records.js";

// A plot 300 px wide with a rule at y 40; readings rise across it from
// below the rule on the left to above it on the right.
const plot = { left: 30, right: 330, level: 40 };
const readings = [[40, 60], [200, 48], [250, 30], [300, 25]];

test("letters the planned level above its rule at the left when that is clear", () => {
  assert.deepEqual(ruleLabelPlace(plot, 120, readings, []), { x: 34, y: 36, anchor: "start" });
});

test("moves the label off the record's mark and label, below the rule", () => {
  // Readings that stay well below the rule on the left.
  const low = [[40, 90], [200, 70], [250, 30], [300, 25]];
  const record = { left: 100, right: 310, top: 10, bottom: 38 };

  assert.deepEqual(ruleLabelPlace(plot, 120, low, [record]), { x: 34, y: 52, anchor: "start" });
});

test("keeps the label off the readings' line", () => {
  // Below the rule at the left the line runs through it; at the right end,
  // below the rule, the line has already risen past it.
  const record = { left: 30, right: 330, top: 10, bottom: 38 };
  assert.deepEqual(ruleLabelPlace(plot, 80, readings, [record]), { x: 326, y: 52, anchor: "end" });
});

test("says so where no place is clear, so a shorter name can be tried", () => {
  const record = { left: 30, right: 330, top: 10, bottom: 38 };
  assert.equal(ruleLabelPlace(plot, 290, readings, [record]), null);
});

test("a label of two lines needs the room of two", () => {
  // Below the rule at the left a single line clears the readings; a second
  // line would run into them, so it goes below the rule at the right end.
  const low = [[40, 70], [200, 60], [250, 30], [300, 25]];
  const record = { left: 30, right: 330, top: 10, bottom: 38 };

  assert.deepEqual(ruleLabelPlace(plot, 60, low, [record]), { x: 34, y: 52, anchor: "start" });
  assert.deepEqual(ruleLabelPlace(plot, 60, low, [record], 2), { x: 326, y: 52, anchor: "end" });
});

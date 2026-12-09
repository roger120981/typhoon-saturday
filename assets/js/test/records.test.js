import { test } from "node:test";
import assert from "node:assert/strict";

import { headLabels, ruleLabelPlace } from "../figures/records.js";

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

// The heads of a record's lines, in a plot from x 30 to 330 with its top at
// y 10, lettered at 6 px a character.
const frame = { left: 30, right: 330, top: 10 };
const narrow = { letter: 6 };

test("letters a line's head above it and to its left, in two lines where there is room", () => {
  const [place] = headLabels([{ x: 200, y: 100, lines: ["Hakone", "0.5 in"] }], frame, narrow);
  assert.deepEqual(place, { x: 195, y: 80, lines: ["Hakone", "0.5 in"] });
});

test("letters it in one line where two would rise above the plot", () => {
  const [place] = headLabels([{ x: 200, y: 25, lines: ["Hakone", "0.5 in"] }], frame, narrow);
  assert.deepEqual(place, { x: 195, y: 19, lines: ["Hakone 0.5 in"] });
});

test("keeps a long name inside the plot, clear of the axis's figures", () => {
  // 27 characters at 6 px: the label ends 162 px from the plot's left edge.
  const [place] = headLabels([{ x: 60, y: 100, lines: ["Yokkaichi, near the circuit", "0 in (0.0 mm)"] }], frame, narrow);
  assert.equal(place.x, 192);
});

test("stacks the labels of heads that meet, the lowest head's nearest its line", () => {
  const far = { x: 200, y: 118, lines: ["Hakone", "0.5 in"] };
  const near = { x: 200, y: 120, lines: ["Yokkaichi", "0.28 in"] };

  assert.deepEqual(headLabels([far, near], frame, narrow), [
    { x: 195, y: 74, lines: ["Hakone", "0.5 in"] },
    { x: 195, y: 100, lines: ["Yokkaichi", "0.28 in"] },
  ]);
});

test("a stacked label takes one line where two would rise above the plot", () => {
  const far = { x: 200, y: 118, lines: ["Hakone", "0.5 in"] };
  const near = { x: 200, y: 120, lines: ["Yokkaichi", "0.28 in"] };
  const [above] = headLabels([far, near], { ...frame, top: 70 }, narrow);

  assert.deepEqual(above, { x: 195, y: 86, lines: ["Hakone 0.5 in"] });
});

test("leaves a head not yet drawn unlettered", () => {
  assert.deepEqual(headLabels([null, { x: 200, y: 100, lines: ["Hakone", "0.5 in"] }], frame, narrow)[0], null);
});

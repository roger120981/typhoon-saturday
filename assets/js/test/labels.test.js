import { test } from "node:test";
import assert from "node:assert/strict";

import { crosses, leaderTo, placeColumn, placeLabel } from "../chart/labels.js";

const frame = { width: 400, height: 300 };
const left = { dx: -10, dy: 20, anchor: "end" };
const right = { dx: 10, dy: 20, anchor: "start" };

test("takes the first place that is inside the frame and free", () => {
  const placed = placeLabel([200, 100], 80, [left, right], frame);

  assert.equal(placed.anchor, "end");
  assert.deepEqual(placed.box, { left: 110, right: 190, top: 110, bottom: 123 });
});

test("passes over a place the frame's edge would cut", () => {
  assert.equal(placeLabel([50, 100], 80, [left, right], frame).anchor, "start");
});

test("passes over a place another label holds", () => {
  const taken = [{ left: 100, right: 195, top: 105, bottom: 125 }];

  assert.equal(placeLabel([200, 100], 80, [left, right], frame, taken).anchor, "start");
});

test("with no free place, slides the first one inside the frame", () => {
  const placed = placeLabel([30, 100], 380, [left, right], frame);

  assert.equal(placed.anchor, "end");
  assert.equal(placed.box.left, 4);
  assert.equal(placed.dx, -10 + (4 - (30 - 10 - 380)));
});

test("with no free place inside the frame, slides in the first that is then free", () => {
  const lower = { dx: -10, dy: 50, anchor: "end" };
  const taken = [{ left: 0, right: 200, top: 105, bottom: 125 }];
  const placed = placeLabel([30, 100], 300, [left, right, lower], frame, taken);

  assert.equal(placed.dy, 50);
  assert.equal(placed.box.left, 4);
});

test("a leader runs to the label's near end, or straight down to a label under the point", () => {
  const beside = placeLabel([200, 100], 80, [left], frame);
  assert.deepEqual(leaderTo([200, 100], beside), { from: [-3, 4], to: [-7, 16] });

  const under = placeLabel([30, 100], 380, [left], frame);
  assert.deepEqual(leaderTo([30, 100], under), { from: [0, 5], to: [0, 8] });
});

test("knows when a line on the chart runs through a label", () => {
  const box = { left: 100, right: 180, top: 90, bottom: 103 };

  assert.equal(crosses(box, [[50, 95], [250, 96]]), true);
  assert.equal(crosses(box, [[50, 60], [120, 96]]), true);
  assert.equal(crosses(box, [[50, 60], [250, 80], [260, 200]]), false);
  assert.equal(crosses(box, [[90, 200], [90, 0]]), false);
});

test("passes over a place a line on the chart runs through", () => {
  const track = [[100, 118], [300, 118]];

  assert.equal(placeLabel([200, 100], 80, [left, right, { dx: -10, dy: 40, anchor: "end" }], frame, [], [track]).dy, 40);
});

test("passes over a place at the frame's foot, where the attribution sits", () => {
  const above = { dx: -10, dy: -20, anchor: "end" };

  assert.equal(placeLabel([200, 280], 80, [left, above], frame).dy, -20);
});

test("stacks a column of labels clear of a line, moving it up or down a step at a time", () => {
  const track = [[0, 150], [400, 150]];
  const column = placeColumn([100, 150], [40, 40, 120], 15, frame, [], [track]);

  assert.equal(column.x, 100);
  assert.deepEqual(column.boxes.map((box) => box.y), [105, 120, 135]);
});

test("keeps a column inside the frame, or gives up where it can find no clear place", () => {
  assert.equal(placeColumn([350, 150], [40, 120], 15, frame).x, 276);

  const ruled = Array.from({ length: 31 }, (_, i) => [[0, i * 10], [400, i * 10]]);
  assert.equal(placeColumn([100, 150], [40], 15, frame, [], ruled), null);
});

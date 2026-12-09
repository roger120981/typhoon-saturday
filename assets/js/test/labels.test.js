import { test } from "node:test";
import assert from "node:assert/strict";

import { crosses, leaderTo, noteSpot, onSheet, placeLabel, ringLabelSpot } from "../chart/labels.js";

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

test("passes over a place the frame's foot cuts", () => {
  const above = { dx: -10, dy: -20, anchor: "end" };

  assert.equal(placeLabel([200, 280], 80, [left, above], frame).dy, -20);
});

// A ring of 96 points round [cx, cy], as the storm's wind rings are.
const ring = ([cx, cy], r) =>
  Array.from({ length: 97 }, (_, i) => {
    const a = ((i % 96) / 96) * 2 * Math.PI;
    return [cx + r * Math.sin(a), cy - r * Math.cos(a)];
  });

test("letters a ring on its own line, at the first preferred ray that is clear", () => {
  const spot = ringLabelSpot(ring([200, 150], 100), 40, frame, { rays: [24] });

  assert.equal(spot.index, 24); // due east
  assert.equal(Math.round(spot.x), 300);
  assert.equal(Math.round(spot.y), 150);
  assert.ok(spot.box.left < 300 && spot.box.right > 300);
});

test("letters a ring that runs out of the frame on the arc that stays in it", () => {
  // Centred off the frame's left edge: only its eastern arc is in view.
  const spot = ringLabelSpot(ring([-150, 150], 300), 40, frame, { rays: [72] });

  assert.ok(spot.x > 4 && spot.x < 396);
  assert.ok(spot.box.left >= 4 && spot.box.right <= 396);
  assert.ok(spot.box.top >= 4 && spot.box.bottom <= 300 - 4);
});

test("keeps a ring's label off the other rings' lines and the labels placed", () => {
  const inner = ring([200, 150], 60);
  const spot = ringLabelSpot(ring([200, 150], 70), 40, frame, { rays: [24, 0], paths: [inner] });

  assert.ok(!crosses(spot.box, inner));

  const taken = [{ left: 250, right: 320, top: 130, bottom: 170 }];
  assert.notEqual(ringLabelSpot(ring([200, 150], 100), 40, frame, { rays: [24], taken }).index, 24);
});

test("has no spot for a ring wholly outside the frame", () => {
  assert.equal(ringLabelSpot(ring([-900, 150], 100), 40, frame), null);
});

test("a point is on the sheet only inside the frame, so a label off it is not slid in", () => {
  assert.equal(onSheet([200, 100], frame), true);
  assert.equal(onSheet([-30, 100], frame), false);
  assert.equal(onSheet([200, 320], frame), false);
  assert.equal(onSheet([410, 10], frame), false);
});

// A printed note beside a lettered label: under it, else over it, else in a
// corner of the band the camera fits, inside that band and clear.
const sheet = { width: 800, height: 600 };
const band = { top: 20, right: 20, bottom: 40, left: 300 };
const note = { width: 200, height: 60 };
const label = { left: 400, right: 520, top: 200, bottom: 214 };

test("sets a note under the label it explains, from the label's left end", () => {
  const spot = noteSpot(label, note, sheet, band);
  assert.deepEqual(spot, { left: 400, top: 220, right: 600, bottom: 280 });
});

test("sets the note over the label where the band's foot cuts it", () => {
  const low = { left: 400, right: 520, top: 500, bottom: 514 };
  assert.deepEqual(noteSpot(low, note, sheet, band), { left: 400, top: 434, right: 600, bottom: 494 });
});

test("aligns the note to the label's right end where the band's edge cuts it", () => {
  const right = { left: 640, right: 760, top: 200, bottom: 214 };
  assert.deepEqual(noteSpot(right, note, sheet, band), { left: 560, top: 220, right: 760, bottom: 280 });
});

test("keeps the note off what is drawn, in a corner of the band if need be", () => {
  const busy = [{ left: 300, right: 780, top: 150, bottom: 520 }];
  assert.deepEqual(noteSpot(label, note, sheet, band, busy), { left: 580, top: 20, right: 780, bottom: 80 });
  assert.equal(noteSpot(label, note, sheet, band, [{ left: 0, right: 800, top: 0, bottom: 600 }]), null);
  assert.deepEqual(noteSpot(null, note, sheet, band), { left: 580, top: 20, right: 780, bottom: 80 });
});

test("a label of several lines holds their height below its first baseline", () => {
  const placed = placeLabel([200, 100], 80, [right], frame, [], [], 3);
  assert.deepEqual(placed.box, { left: 210, right: 290, top: 110, bottom: 149 });
  // A place whose lower lines the frame's foot would cut is passed over.
  const low = placeLabel([200, 250], 80, [right, { dx: 10, dy: -20, anchor: "start" }], frame, [], [], 3);
  assert.equal(low.dy, -20);
});

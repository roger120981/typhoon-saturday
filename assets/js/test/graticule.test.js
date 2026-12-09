import { test } from "node:test";
import assert from "node:assert/strict";

import { edgeCrossings, formatDegree, graticule, spaced, stepFor } from "../chart/graticule.js";

test("draws 5-degree lines at the scale of the ocean and finer ones closer in", () => {
  assert.deepEqual(stepFor(3.3), { step: 5, major: 10 });
  assert.deepEqual(stepFor(5), { step: 5, major: 10 });
  assert.equal(stepFor(7.2).step, 1);
  assert.ok(stepFor(13.2).step < 1 / 60 + 1e-9);
  // Steps only get finer as the chart zooms in.
  let previous = Infinity;
  for (let zoom = 0; zoom <= 16; zoom += 0.5) {
    const { step } = stepFor(zoom);
    assert.ok(step <= previous, `zoom ${zoom}`);
    previous = step;
  }
});

test("lines cover the bounds, meridians and parallels, the major ones marked", () => {
  const lines = graticule([[128, 21], [146, 39]], { step: 5, major: 10 });
  const meridians = lines.features.filter((f) => f.properties.axis === "lng");
  const parallels = lines.features.filter((f) => f.properties.axis === "lat");

  assert.deepEqual(meridians.map((f) => f.properties.value), [125, 130, 135, 140, 145, 150]);
  assert.deepEqual(parallels.map((f) => f.properties.value), [20, 25, 30, 35, 40]);
  assert.deepEqual(meridians.map((f) => f.properties.major), [false, true, false, true, false, true]);

  const [south, north] = [meridians[0].geometry.coordinates[0], meridians[0].geometry.coordinates.at(-1)];
  assert.ok(south[1] <= 21 && north[1] >= 39);
});

test("labels degrees as a chart does", () => {
  assert.equal(formatDegree(140, "lng"), "140°E");
  assert.equal(formatDegree(-20, "lng"), "20°W");
  assert.equal(formatDegree(35, "lat"), "35°N");
  assert.equal(formatDegree(-5, "lat"), "5°S");
  assert.equal(formatDegree(136 + 30 / 60, "lng"), "136°30′E");
  assert.equal(formatDegree(34 + 50 / 60, "lat"), "34°50′N");
  assert.equal(formatDegree(180, "lng"), "180°");
});

test("finds where a line crosses the frame", () => {
  const frame = { left: 0, top: 0, right: 100, bottom: 50 };

  // A vertical meridian at x = 40 crosses the top and the bottom.
  assert.deepEqual(edgeCrossings([40, 10], [40, 30], frame), [
    { edge: "top", x: 40, y: 0 },
    { edge: "bottom", x: 40, y: 50 },
  ]);

  // A horizontal parallel at y = 20 crosses the left and the right.
  assert.deepEqual(edgeCrossings([10, 20], [60, 20], frame), [
    { edge: "left", x: 0, y: 20 },
    { edge: "right", x: 100, y: 20 },
  ]);

  // A line outside the frame does not cross it.
  assert.deepEqual(edgeCrossings([200, 0], [200, 10], frame), []);
});

test("keeps an edge's labels apart where a tilted chart crowds its lines", () => {
  const along = [10, 40, 90, 120, 200, 205];

  assert.deepEqual(spaced(along, 72), [10, 90, 200]);
  assert.deepEqual(spaced([300, 100, 120], 72), [300, 100]);
});

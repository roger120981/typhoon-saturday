import { test } from "node:test";
import assert from "node:assert/strict";

import { cutLine, destination, distanceKm, tickAcross, windRing } from "../chart/geometry.js";

const NM = 1.852;
const center = [138.2, 33.7];

test("destination and distance agree along a great circle", () => {
  for (const bearing of [0, 45, 135, 225, 315]) {
    const point = destination(center, bearing, 500);
    assert.ok(Math.abs(distanceKm(center, point) - 500) < 1e-6);
  }

  assert.ok(destination(center, 0, 111.2)[1] > 34.69 && destination(center, 0, 111.2)[1] < 34.71);
});

test("a ring of equal quadrant radii is a circle, closed", () => {
  const ring = windRing(center, [100, 100, 100, 100], 72);

  assert.equal(ring.length, 73);
  assert.deepEqual(ring[0], ring[72]);
  for (const point of ring) assert.ok(Math.abs(distanceKm(center, point) - 100 * NM) < 1e-6);
});

test("a ring passes through each quadrant's radius at the quadrant's middle", () => {
  // JTWC quadrants: NE, SE, SW, NW.
  const radii = [300, 280, 260, 360];
  const ring = windRing(center, radii, 72);

  for (const [quadrant, bearing] of [45, 135, 225, 315].entries()) {
    const point = ring[bearing / 5];
    assert.ok(Math.abs(distanceKm(center, point) - radii[quadrant] * NM) < 1e-6);
  }
});

test("a ring stays between the smallest and largest radius, with no kinks", () => {
  const radii = [330, 320, 240, 290];
  const ring = windRing(center, radii, 144);
  const distances = ring.map((point) => distanceKm(center, point));

  for (const d of distances) {
    assert.ok(d >= 240 * NM - 1e-6 && d <= 330 * NM + 1e-6);
  }

  // Smooth: consecutive steps change the radius by little.
  for (let i = 1; i < distances.length; i++) {
    assert.ok(Math.abs(distances[i] - distances[i - 1]) < 15, `step ${i}`);
  }
});

test("there is no ring without radii", () => {
  assert.equal(windRing(center, null), null);
  assert.equal(windRing(center, [0, 0, 0, 0]), null);
});

test("cuts a line at a fraction of its length", () => {
  const line = [
    [0, 0],
    [1, 0],
    [2, 0],
  ];

  assert.deepEqual(cutLine(line, 0), [[0, 0]]);
  assert.deepEqual(cutLine(line, 1), line);

  const half = cutLine(line, 0.25);
  assert.equal(half.length, 2);
  assert.ok(Math.abs(half[1][0] - 0.5) < 1e-6);
  assert.deepEqual(cutLine(line, 0.75).slice(0, 2), [
    [0, 0],
    [1, 0],
  ]);
});

test("rules a tick across a line at a point, square to the line", () => {
  const [[ax, ay], [bx, by]] = tickAcross([100, 100], [110, 100], 8);

  assert.deepEqual([ax, ay, bx, by].map(Math.round), [100, 92, 100, 108]);

  const slanted = tickAcross([0, 0], [3, 4], 5);
  const [[cx, cy], [dx, dy]] = slanted;
  assert.ok(Math.abs((dx - cx) * 3 + (dy - cy) * 4) < 1e-9);
  assert.ok(Math.abs(Math.hypot(dx - cx, dy - cy) - 10) < 1e-9);
});

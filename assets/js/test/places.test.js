import { test } from "node:test";
import assert from "node:assert/strict";

import { approachBand, readableAngle, struckName } from "../chart/places.js";

test("letters a dimension line so it reads left to right, whichever way it runs", () => {
  assert.equal(readableAngle([0, 0], [10, 0]), 0);
  assert.equal(readableAngle([10, 0], [0, 0]), 0);
  assert.equal(readableAngle([0, 0], [10, 10]), 45);
  assert.equal(readableAngle([10, 10], [0, 0]), 45);
  assert.equal(readableAngle([0, 10], [10, 0]), -45);
});

test("names the places the storm struck, approximate positions said so, in the reader's units", () => {
  // (The landfall's time is already "about": its label does not hedge twice.)
  assert.equal(struckName("landfall_izu", true, "us"), "Landfall, about 19:00 JST");
  assert.equal(struckName("hoyasu_levee_breach", true, "metric"), "Levee breach, Hoyasu (approx.)");
  assert.match(struckName("hakone_station", false, "metric"), /^Hakone, 922\.5\smm on Saturday$/);
  assert.match(struckName("hakone_station", false, "us"), /^Hakone, 36\.3\sin \(922\.5\smm\) on Saturday$/);
  assert.equal(struckName("suzuka_circuit", false, "us"), null);
});

test("the dimension line's lettering holds a band along it, for labels to keep clear of", () => {
  // A level line 100 px long, lettered 200 px wide above and 160 px below.
  const [line, above, below] = approachBand([0, 50], [100, 50], 200, 160);

  assert.deepEqual(line, [[0, 50], [100, 50]]);
  assert.deepEqual(above, [[-50, 40], [150, 40]]);
  assert.deepEqual(below, [[-30, 60], [130, 60]]);
});

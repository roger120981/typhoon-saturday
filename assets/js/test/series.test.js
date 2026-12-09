import { test } from "node:test";
import assert from "node:assert/strict";

import { axisTicks, cumulative, displayUnit, extreme, parseSeries, reached, upTo } from "../figures/series.js";

const at = (iso) => Date.parse(iso);

// A time-series value as the CMS stores it: values stamped at the end of
// each 10-minute interval.
const rain = parseSeries({
  unit: "mm",
  points: [
    ["2019-10-11T14:50:00Z", 5],
    ["2019-10-11T15:00:00Z", 1],
    ["2019-10-11T15:10:00Z", 2],
    ["2019-10-11T15:20:00Z", 0.5],
    ["2019-10-11T15:30:00Z", null],
    ["2019-10-11T15:40:00Z", 3],
  ],
});

test("reads a series' points in time order, skipping gaps", () => {
  assert.equal(rain.unit, "mm");
  assert.equal(rain.points.length, 5);
  assert.deepEqual(rain.points[0], { t: at("2019-10-11T14:50:00Z"), v: 5 });
});

test("accumulates rain over a window, from zero at its start", () => {
  const day = cumulative(rain.points, at("2019-10-11T15:00:00Z"), at("2019-10-11T15:40:00Z"));

  assert.deepEqual(
    day.map(({ v }) => v),
    [0, 2, 2.5, 5.5],
  );
  assert.equal(day[0].t, at("2019-10-11T15:00:00Z"));
  assert.equal(day.at(-1).t, at("2019-10-11T15:40:00Z"));
});

test("finds a series' first lowest and highest values", () => {
  assert.deepEqual(extreme(rain.points, "max"), { t: at("2019-10-11T14:50:00Z"), v: 5 });
  assert.deepEqual(extreme(rain.points, "min"), { t: at("2019-10-11T15:20:00Z"), v: 0.5 });
});

test("reveals a continuous record up to the chart's time, ending between readings", () => {
  const shown = upTo(rain.points, at("2019-10-11T15:05:00Z"));

  assert.equal(shown.length, 3);
  assert.deepEqual(shown.at(-1), { t: at("2019-10-11T15:05:00Z"), v: 1.5 });
  assert.deepEqual(upTo(rain.points, at("2019-10-11T14:00:00Z")), []);
  assert.equal(upTo(rain.points, at("2019-10-12T00:00:00Z")).length, 5);
});

test("reveals sparse readings only as each is reached, never between them", () => {
  const sparse = parseSeries({
    unit: "m",
    points: [
      ["2019-10-12T07:00:00Z", 1.8],
      ["2019-10-12T14:00:00Z", 8.45],
    ],
  }).points;

  assert.equal(reached(sparse, at("2019-10-12T13:59:00Z")).length, 1);
  assert.equal(reached(sparse, at("2019-10-12T14:00:00Z")).length, 2);
});

test("reads each axis in the reader's unit: US customary, or the measured one", () => {
  assert.equal(displayUnit("mm", "us"), "in");
  assert.equal(displayUnit("mm", "metric"), "mm");
  assert.equal(displayUnit("hPa", "us"), "inHg");
  assert.equal(displayUnit("m/s", "us"), "mph");
  assert.equal(displayUnit("m/s", "metric"), "m/s");
  assert.equal(displayUnit("m", "us"), "ft");
  // A modelled speed reads in km/h for metric readers.
  assert.equal(displayUnit("m/s", "metric", { metric: "km/h" }), "km/h");
});

test("rules an axis at round values of the reader's unit, placed in the data's", () => {
  const metric = axisTicks([0, 950], "mm", "metric");
  assert.deepEqual(
    metric.map(({ label }) => label),
    ["0", "200", "400", "600", "800"],
  );
  assert.equal(metric[1].value, 200);

  const us = axisTicks([0, 950], "mm", "us");
  assert.deepEqual(
    us.map(({ label }) => label),
    ["0", "10", "20", "30"],
  );
  assert.ok(Math.abs(us[1].value - 254) < 1e-9);

  const pressure = axisTicks([982, 1019], "hPa", "us", { count: 3 });
  assert.deepEqual(
    pressure.map(({ label }) => label),
    ["29.0", "29.5", "30.0"],
  );

  const tenths = axisTicks([0, 4], "km", "metric", { count: 4 });
  assert.deepEqual(
    tenths.map(({ label }) => label),
    ["0", "1", "2", "3", "4"],
  );
});

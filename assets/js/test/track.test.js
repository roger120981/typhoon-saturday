import { test } from "node:test";
import assert from "node:assert/strict";

import {
  dateStamps,
  fixStamps,
  formatJst,
  formatUtc,
  parseTrack,
  readout,
  stateAt,
  timeAt,
} from "../chart/track.js";

// Four JTWC fixes of Hagibis, as /data/hagibis_track_jtwc.json serves them.
const track = {
  fixes: [
    { time: "2019-10-06T18:00:00Z", lat: 14.9, lng: 151.1, wind_kt: 70, pressure_mb: 982,
      radii_34_nm: [110, 110, 130, 110], radii_50_nm: [56, 56, 68, 56], radii_64_nm: [29, 29, 36, 29] },
    { time: "2019-10-07T00:00:00Z", lat: 15.2, lng: 149.5, wind_kt: 105, pressure_mb: 953,
      radii_34_nm: [150, 130, 150, 130], radii_50_nm: [83, 70, 83, 70], radii_64_nm: [44, 37, 44, 37] },
    { time: "2019-10-07T06:00:00Z", lat: 15.6, lng: 148.2, wind_kt: 140, pressure_mb: 921,
      radii_34_nm: [180, 140, 160, 150], radii_50_nm: null, radii_64_nm: null },
    { time: "2019-10-07T10:00:00Z", lat: 15.9, lng: 147.0, wind_kt: 160, pressure_mb: 898,
      radii_34_nm: null, radii_50_nm: null, radii_64_nm: null },
  ],
};

const fixes = parseTrack(track);
const at = (iso) => Date.parse(iso);

test("before the first fix nothing is drawn", () => {
  const state = stateAt(fixes, at("2019-10-06T12:00:00Z"));

  assert.equal(state.index, -1);
  assert.equal(state.fix, null);
  assert.deepEqual(state.path, []);
});

test("on a fix, the track ends there and that fix is current", () => {
  const state = stateAt(fixes, at("2019-10-07T00:00:00Z"));

  assert.equal(state.index, 1);
  assert.equal(state.fix.wind_kt, 105);
  assert.deepEqual(state.path, [
    [151.1, 14.9],
    [149.5, 15.2],
  ]);
});

test("between fixes, the track runs on to an interpolated head; the fix stays", () => {
  const state = stateAt(fixes, at("2019-10-07T03:00:00Z"));

  assert.equal(state.index, 1);
  assert.equal(state.path.length, 3);
  const [lng, lat] = state.path[2];
  assert.ok(Math.abs(lng - 148.85) < 1e-9 && Math.abs(lat - 15.4) < 1e-9);
  assert.ok(Math.abs(state.fraction - 0.5) < 1e-9);
});

test("uneven intervals interpolate by time", () => {
  const state = stateAt(fixes, at("2019-10-07T08:00:00Z"));

  assert.equal(state.index, 2);
  assert.ok(Math.abs(state.fraction - 0.5) < 1e-9);
});

test("after the last fix the whole track is drawn", () => {
  const state = stateAt(fixes, at("2019-10-09T00:00:00Z"));

  assert.equal(state.index, 3);
  assert.equal(state.path.length, 4);
  assert.equal(state.fraction, 0);
});

test("maps a chapter's progress onto its stretch of time, clamped", () => {
  const range = ["2019-10-04T12:00:00Z", "2019-10-10T00:00:00Z"];

  assert.equal(timeAt(0, range), at(range[0]));
  assert.equal(timeAt(1, range), at(range[1]));
  assert.equal(timeAt(-1, range), at(range[0]));
  assert.equal(timeAt(0.5, range), (at(range[0]) + at(range[1])) / 2);
});

test("stamps the date on each fix at 00 UTC", () => {
  assert.deepEqual(
    dateStamps(fixes).map(({ label, index }) => [label, index]),
    [["7 Oct", 1]],
  );
});

test("writes times in JST with UTC beside them", () => {
  const time = at("2019-10-07T12:00:00Z");

  assert.equal(formatJst(time), "Mon 7 Oct, 21:00 JST");
  assert.equal(formatUtc(time), "12:00 UTC");
  assert.equal(formatJst(at("2019-10-11T18:30:00Z")), "Sat 12 Oct, 03:30 JST");
});

test("the readout gives the chart's time, to ten minutes, and the fix its values are from", () => {
  const lines = readout(at("2019-10-07T08:47:00Z"), fixes[2]);

  assert.equal(lines.time, "Mon 7 Oct, 17:40 JST");
  assert.equal(lines.utc, "08:40 UTC");
  assert.equal(lines.fix, "Values at the 15:00 JST fix");

  const onFix = readout(at("2019-10-07T06:00:00Z"), fixes[2]);
  assert.equal(onFix.time, "Mon 7 Oct, 15:00 JST");
  assert.equal(onFix.fix, "Values at the 15:00 JST fix");
});

test("close in, stamps every fix with its day and time in JST", () => {
  assert.deepEqual(fixStamps(fixes), [
    { index: 0, label: "Mon 03:00" },
    { index: 1, label: "Mon 09:00" },
    { index: 2, label: "Mon 15:00" },
    { index: 3, label: "Mon 19:00" },
  ]);
});

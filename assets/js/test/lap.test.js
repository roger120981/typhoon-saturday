import { test } from "node:test";
import assert from "node:assert/strict";

import { createLapControl, lapAt, lapClock, parseLap, toLngLat } from "../chart/lap.js";

// Three samples of a lap, as /data/suzuka_lap_trace.json serves them:
// [t ms, s m, x m, z m, yaw, v m/s, throttle, brake, steer, gear].
const data = {
  lap_time_s: 0.2,
  trace: {
    hz: 10,
    length_m: 20,
    samples: [
      [0, 0, 0, 0, 0, 40, 1, 0, 0, 7],
      [100, 4, 0, -4, 0, 60, 1, 0, 0, 8],
      [200, 20, 1000, -4, 0, 80, 1, 0, 0, 8],
    ],
  },
};

test("maps the lap's metres back to longitude and latitude about the circuit", () => {
  const [lng0, lat0] = toLngLat([0, 0]);
  assert.equal(lng0, 136.5327);
  assert.equal(lat0, 34.8437);

  // A kilometre east and north: WGS 84 radii at 34.8437° N.
  const [lng, lat] = toLngLat([1000, -1000]);
  assert.ok(Math.abs((lng - lng0) * 91465 - 1000) < 5);
  assert.ok(Math.abs((lat - lat0) * 110931 - 1000) < 5);
});

test("reads the lap's samples, its time and its length", () => {
  const lap = parseLap(data);

  assert.equal(lap.duration, 200);
  assert.equal(lap.length, 20);
  assert.equal(lap.samples.length, 3);
  assert.deepEqual(lap.samples[1].position, toLngLat([0, -4]));
  assert.equal(lap.top, 80);
});

test("interpolates the car's place, distance and speed at a moment of the lap", () => {
  const lap = parseLap(data);
  const at = lapAt(lap, 150);

  assert.equal(at.index, 1);
  assert.equal(at.s, 12);
  assert.equal(at.v, 70);
  assert.deepEqual(at.position, toLngLat([500, -4]));

  assert.equal(lapAt(lap, -5).s, 0);
  assert.equal(lapAt(lap, 999).s, 20);
});

test("writes lap time as minutes, seconds and thousandths", () => {
  assert.equal(lapClock(87_064), "1:27.064");
  assert.equal(lapClock(5_300), "0:05.300");
  assert.equal(lapClock(0), "0:00.000");
});

test("the lap follows the scroll until it is played", () => {
  const control = createLapControl(1000);

  assert.equal(control.at(0), null);
  assert.equal(control.playing, false);
});

test("plays in real time from where the scroll left it, and stops at the line", () => {
  const control = createLapControl(1000);

  control.press(100, 0.25);
  assert.equal(control.playing, true);
  assert.equal(control.at(600), 0.75);
  assert.equal(control.at(2000), 1);
  assert.equal(control.playing, false);

  // Held at the line until the reader scrolls on.
  assert.equal(control.at(3000), 1);
  control.scrolled();
  assert.equal(control.at(3000), null);
});

test("pauses where it is, resumes from there, and starts again from the line", () => {
  const control = createLapControl(1000);

  control.press(0, 0);
  control.press(400, 0);
  assert.equal(control.playing, false);
  assert.equal(control.at(900), 0.4);

  control.press(1000, 0);
  assert.equal(control.at(1100), 0.5);

  const fresh = createLapControl(1000);
  fresh.press(0, 1);
  assert.equal(fresh.at(250), 0.25);
});

test("scrolling while it plays does not stop it; leaving the chapter does", () => {
  const control = createLapControl(1000);

  control.press(0, 0);
  control.scrolled();
  assert.equal(control.at(500), 0.5);

  control.stop();
  assert.equal(control.at(600), null);
  assert.equal(control.playing, false);
});

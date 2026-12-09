// The reconstructed lap of chapter 5: the car's place on the centreline at
// a moment of the lap, read from /data/suzuka_lap_trace.json, and the
// control that lets the reader play it in real time.
//
// The trace is an illustrative reconstruction, not telemetry: a point-mass
// model along the OpenStreetMap centreline, scaled to the 2019 pole time.
// Its samples are [t ms, s m, x m, z m, yaw, v m/s, throttle, brake, steer,
// gear], with x east and z south in metres about the circuit's centre.

import { pathOf, set, show, svg, text } from "./svg.js";

// The trace's local tangent plane: origin at the circuit's centre, metres
// per degree from the WGS 84 radii at the origin's latitude.
const ORIGIN = [136.5327, 34.8437];
const A = 6378137;
const E2 = 0.00669437999014;
const PHI = (ORIGIN[1] * Math.PI) / 180;
const W = 1 - E2 * Math.sin(PHI) ** 2;
const N = A / Math.sqrt(W);
const M = (A * (1 - E2)) / W ** 1.5;
const PER_DEGREE_LNG = (N * Math.cos(PHI) * Math.PI) / 180;
const PER_DEGREE_LAT = (M * Math.PI) / 180;

export const NOTICE = "Illustrative reconstruction, not official telemetry";

export function toLngLat([x, z]) {
  return [ORIGIN[0] + x / PER_DEGREE_LNG, ORIGIN[1] - z / PER_DEGREE_LAT];
}

export function parseLap(data) {
  const samples = data.trace.samples.map(([t, s, x, z, , v]) => ({ t, s, x, z, v, position: toLngLat([x, z]) }));
  return {
    duration: Math.round(data.lap_time_s * 1000),
    length: data.trace.length_m,
    samples,
    top: Math.max(...samples.map(({ v }) => v)),
  };
}

// The car at `t` milliseconds into the lap, interpolated between samples;
// `index` is the sample at or before it.
export function lapAt(lap, t) {
  const { samples } = lap;
  const time = Math.min(Math.max(t, 0), samples.at(-1).t);
  let index = 0;
  while (index < samples.length - 2 && samples[index + 1].t <= time) index++;

  const a = samples[index];
  const b = samples[index + 1] ?? a;
  const f = b.t > a.t ? Math.min(1, (time - a.t) / (b.t - a.t)) : 0;
  const lerp = (key) => a[key] + (b[key] - a[key]) * f;
  const [x, z, s, v] = [lerp("x"), lerp("z"), lerp("s"), lerp("v")];

  return { t: time, index, s, v, position: toLngLat([x, z]) };
}

const pad = (value, width) => String(value).padStart(width, "0");

// 87064 ms as "1:27.064".
export function lapClock(ms) {
  const total = Math.max(0, Math.round(ms));
  const minutes = Math.floor(total / 60_000);
  const seconds = Math.floor((total % 60_000) / 1000);
  return `${minutes}:${pad(seconds, 2)}.${pad(total % 1000, 3)}`;
}

// Whether the lap follows the scroll or is played. `at(now)` is the lap's
// fraction while it is played or held, else null (the scroll decides).
// Pressing plays from where the lap is shown, in real time, or pauses it;
// at the line it stops and holds. A held lap gives way to the scroll when
// the reader scrolls on; a playing one only when the chapter is left.
export function createLapControl(duration) {
  let mode = "scroll";
  let from = 0;
  let started = 0;
  let held = 0;

  const control = {
    get playing() {
      return mode === "playing";
    },
    at(now) {
      if (mode === "held") return held;
      if (mode !== "playing") return null;
      const fraction = from + (now - started) / duration;
      if (fraction < 1) return fraction;
      mode = "held";
      held = 1;
      return 1;
    },
    press(now, shown) {
      if (mode === "playing") {
        held = control.at(now);
        if (mode === "playing") mode = "held";
        return;
      }
      const start = mode === "held" ? held : shown;
      from = start >= 1 ? 0 : start;
      started = now;
      mode = "playing";
    },
    scrolled() {
      if (mode === "held") mode = "scroll";
    },
    stop() {
      mode = "scroll";
    },
  };
  return control;
}

// The car on the chart: a dot with a tick the way it is heading, and the
// notice in the frame's corner whenever the lap is shown.
export function createLapLayer({ sheet, lap }) {
  const group = svg("g", { class: "lap" }, sheet);
  const heading = svg("path", { class: "lap-heading" }, group);
  const car = svg("circle", { class: "lap-car", r: 5.5 }, group);
  const notice = svg("text", { class: "lap-notice", "text-anchor": "end" }, group);
  text(notice, NOTICE);

  return {
    draw(state, { project, frame }) {
      const visible = state.lap !== null && state.lap !== undefined;
      show(group, visible);
      if (!visible) return;

      const now = lapAt(lap, state.lap * lap.duration);
      const ahead = lapAt(lap, now.t + 150);
      const [x, y] = project(now.position);
      const [ax, ay] = project(ahead.position);
      const length = Math.hypot(ax - x, ay - y);
      set(car, { cx: x.toFixed(1), cy: y.toFixed(1) });
      set(heading, {
        d: length > 0.5 ? pathOf([[x, y], [x + ((ax - x) / length) * 13, y + ((ay - y) / length) * 13]]) : "",
      });
      set(notice, { x: (frame.width - 12).toFixed(1), y: 22 });
    },
  };
}

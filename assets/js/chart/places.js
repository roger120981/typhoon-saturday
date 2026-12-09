// What the chart marks beside the storm: its closest approach to the
// circuit, drawn as a dimension line once the chart reaches it (chapter 3),
// and the places it struck (chapter 4): the landfall on the Izu Peninsula,
// Hakone's record rain, and on the Chikuma the Tategahana gauge and the
// levee breach at Hoyasu. Landfall and breach are in red; a position the
// `places` layer gives as approximate says so in its label.
//
// The approach is our estimate (the `closest_approach` map layer): the line
// runs from the circuit to the storm's centre on the JTWC track at that
// moment, lettered with the distance in the reader's units and marked as an
// estimate.

import { display, figure } from "../units.js";
import { placeLabel } from "./labels.js";
import { drawOn, set, show, svg, text } from "./svg.js";

const TICK = 6;

// The angle, in degrees, at which text along a line from `a` to `b` reads
// left to right.
export function readableAngle([ax, ay], [bx, by]) {
  let angle = (Math.atan2(by - ay, bx - ax) * 180) / Math.PI;
  if (angle > 90) angle -= 180;
  if (angle < -90) angle += 180;
  return angle;
}

function createApproach(layer, { from, to, time }) {
  const group = svg("g", { class: "approach" }, layer);
  const line = svg("path", { class: "dimension", pathLength: 1, "stroke-dasharray": "1 1" }, group);
  const ticks = svg("path", { class: "dimension-tick" }, group);
  const label = svg("g", { class: "dimension-label" }, group);
  const above = svg("text", { "text-anchor": "middle", y: -6 }, label);
  const below = svg("text", { "text-anchor": "middle", y: 14, class: "dimension-note" }, label);
  let drawn = false;
  let units = null;

  return {
    draw(state, { project, reducedMotion, units: system }) {
      const visible = state.approach && state.time >= time;
      show(group, visible);
      if (!visible) {
        drawn = false;
        return;
      }

      const a = project(from);
      const b = project(to);
      const length = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1;
      const [nx, ny] = [-(b[1] - a[1]) / length, (b[0] - a[0]) / length];
      set(line, { d: `M${a[0].toFixed(1)} ${a[1].toFixed(1)}L${b[0].toFixed(1)} ${b[1].toFixed(1)}` });
      set(ticks, {
        d: [a, b]
          .map(([x, y]) => `M${(x - nx * TICK).toFixed(1)} ${(y - ny * TICK).toFixed(1)}L${(x + nx * TICK).toFixed(1)} ${(y + ny * TICK).toFixed(1)}`)
          .join(""),
      });

      const [mx, my] = [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2];
      set(label, { transform: `translate(${mx.toFixed(1)} ${my.toFixed(1)}) rotate(${readableAngle(a, b).toFixed(1)})` });

      if (units !== system) {
        units = system;
        text(above, `Closest approach, about ${display(figure("190", "km"), system)}`);
        text(below, "our estimate, about 16:20 JST");
      }

      if (!drawn) {
        drawn = true;
        drawOn(line, reducedMotion, 900);
      }
    },
  };
}

// The places of chapter 4, by their id in the `places` layer. Hakone's
// figure is its Saturday total in the hakone_rain_10min series.
const STRUCK = {
  landfall_izu: { mark: "square", warning: true, name: () => "Landfall, about 19:00 JST" },
  hakone_station: { mark: "dot", name: (units) => `Hakone, ${display(figure("922.5", "mm"), units)} on Saturday` },
  tategahana_gauge: { mark: "triangle", name: () => "Tategahana gauge" },
  hoyasu_levee_breach: { mark: "breach", warning: true, name: () => "Levee breach, Hoyasu" },
};

const MARKS = {
  square: (group) => svg("rect", { x: -4, y: -4, width: 8, height: 8, class: "struck-mark" }, group),
  dot: (group) => svg("circle", { r: 3.25, class: "struck-mark struck-mark--solid" }, group),
  triangle: (group) => svg("path", { d: "M0 -4.5L4.5 3.5H-4.5Z", class: "struck-mark struck-mark--solid" }, group),
  breach: (group) => svg("path", { d: "M-4 -4L4 4M4 -4L-4 4", class: "struck-mark" }, group),
};

const BESIDE = [
  { dx: 9, dy: 4, anchor: "start" },
  { dx: -9, dy: 4, anchor: "end" },
  { dx: 0, dy: -10, anchor: "start" },
  { dx: 0, dy: 18, anchor: "start" },
  { dx: 0, dy: -10, anchor: "end" },
  { dx: 0, dy: 18, anchor: "end" },
];

// A struck place's label, or null for a place chapter 4 does not mark.
export function struckName(id, approximate, units) {
  const spec = STRUCK[id];
  if (!spec) return null;
  return spec.name(units) + (approximate ? " (approx.)" : "");
}

// About how wide a letter of the 11.5px lettering is.
const LETTER = 6.6;

function createStruck(layer, features) {
  const group = svg("g", { class: "struck" }, layer);
  const places = features
    .filter((feature) => STRUCK[feature.properties?.id])
    .map((feature) => {
      const spec = STRUCK[feature.properties.id];
      const node = svg("g", { class: spec.warning ? "struck-place struck-place--warning" : "struck-place" }, group);
      MARKS[spec.mark](node);
      return {
        id: feature.properties.id,
        spec,
        node,
        label: svg("text", { class: "struck-label" }, group),
        position: feature.geometry.coordinates,
        approximate: feature.properties.approximate === true,
      };
    });

  return {
    draw(state, { project, frame, units, drawn = { taken: [], paths: [] } }) {
      // Each place is hidden by itself: a child shown as visible would
      // show through its hidden group.
      if (!state.places) {
        for (const place of places) {
          show(place.node, false);
          show(place.label, false);
        }
        return;
      }

      const taken = [...drawn.taken];
      for (const place of places) {
        const [x, y] = project(place.position);
        const inFrame = x > 0 && y > 0 && x < frame.width && y < frame.height;
        show(place.node, inFrame);
        show(place.label, inFrame);
        if (!inFrame) continue;

        const name = struckName(place.id, place.approximate, units);
        const spot = placeLabel([x, y], name.length * LETTER, BESIDE, frame, taken, drawn.paths);
        taken.push(spot.box, { left: x - 6, right: x + 6, top: y - 6, bottom: y + 6 });
        set(place.node, { transform: `translate(${x.toFixed(1)} ${y.toFixed(1)})` });
        set(place.label, {
          x: (x + spot.dx).toFixed(1),
          y: (y + spot.dy).toFixed(1),
          "text-anchor": spot.anchor,
          class: place.spec.warning ? "struck-label struck-label--warning" : "struck-label",
        });
        text(place.label, name);
      }
    },
  };
}

export function createPlaces({ sheet, approach, places }) {
  const layer = svg("g", { class: "places" }, sheet);
  const parts = [];

  const line = approach?.features?.find((feature) => feature.properties?.id === "jtwc_line");
  if (line) {
    const [from, to] = line.geometry.coordinates;
    parts.push(createApproach(layer, { from, to, time: Date.parse(line.properties.time_utc) }));
  }

  if (places?.features) parts.push(createStruck(layer, places.features));

  return {
    draw(state, env) {
      for (const part of parts) part.draw(state, env);
    },
  };
}

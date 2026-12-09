// What the chart marks beside the storm: its closest approach to the
// circuit, drawn as a dimension line once the chart reaches it (chapter 3).
//
// The approach is our estimate (the `closest_approach` map layer): the line
// runs from the circuit to the storm's centre on the JTWC track at that
// moment, lettered with the distance in the reader's units and marked as an
// estimate.

import { display, figure } from "../units.js";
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

export function createPlaces({ sheet, approach }) {
  const layer = svg("g", { class: "places" }, sheet);
  const parts = [];

  const line = approach?.features?.find((feature) => feature.properties?.id === "jtwc_line");
  if (line) {
    const [from, to] = line.geometry.coordinates;
    parts.push(createApproach(layer, { from, to, time: Date.parse(line.properties.time_utc) }));
  }

  return {
    draw(state, env) {
      for (const part of parts) part.draw(state, env);
    },
  };
}

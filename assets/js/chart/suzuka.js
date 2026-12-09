// Suzuka on the chart. At ocean and regional scale it is a small cross with
// a leader to its name; close in, the circuit's centreline is inked as the
// reader scrolls, then the pit lane, then a tick at the start/finish line.

import { cutLine } from "./geometry.js";
import { pathOf, set, show, svg, text } from "./svg.js";

// Below this zoom the circuit is too small to draw: the cross stands for it.
const CLOSE_ZOOM = 10.5;
const CROSS = 5;

export function createSuzuka({ sheet, point, centreline, pitLane, startFinish }) {
  const layer = svg("g", { class: "suzuka" }, sheet);

  const marker = svg("g", { class: "suzuka-marker" }, layer);
  const cross = svg("path", { class: "cross" }, marker);
  const leader = svg("path", { class: "leader" }, marker);
  const name = svg("text", { class: "place", "text-anchor": "end" }, marker);
  text(name, "Suzuka Circuit");

  const circuit = svg("g", { class: "suzuka-circuit" }, layer);
  const track = svg("path", { class: "circuit" }, circuit);
  const pit = svg("path", { class: "pitlane" }, circuit);
  const tick = svg("path", { class: "tick" }, circuit);
  const circuitName = svg("text", { class: "place" }, circuit);
  const pitName = svg("text", { class: "place place--small", "text-anchor": "end" }, circuit);
  text(circuitName, "Suzuka Circuit");
  text(pitName, "Pit lane");

  const west = centreline.reduce((min, [lng]) => Math.min(min, lng), Infinity);
  const north = centreline.reduce((max, [, lat]) => Math.max(max, lat), -Infinity);

  return {
    draw(state, { project, zoom }) {
      const close = state.circuit > 0 && zoom >= CLOSE_ZOOM;
      show(marker, !close);
      show(circuit, close);

      if (!close) {
        const [x, y] = project(point);
        set(cross, { d: `M${x - CROSS} ${y}H${x + CROSS}M${x} ${y - CROSS}V${y + CROSS}` });
        set(leader, { d: pathOf([[x - 3, y - 3], [x - 30, y - 30], [x - 36, y - 30]]) });
        set(name, { x: (x - 40).toFixed(1), y: (y - 26).toFixed(1) });
        return;
      }

      // The centreline over the first 80 % of the drawing, the pit lane over
      // the rest.
      const lap = Math.min(1, state.circuit / 0.8);
      const lane = Math.max(0, (state.circuit - 0.8) / 0.2);

      set(track, { d: pathOf(cutLine(centreline, lap).map(project)) });
      set(pit, { d: lane > 0 ? pathOf(cutLine(pitLane, lane).map(project)) : "" });

      const [sx, sy] = project(startFinish);
      set(tick, { d: lap >= 1 ? `M${(sx - 7).toFixed(1)} ${(sy - 7).toFixed(1)}L${(sx + 7).toFixed(1)} ${(sy + 7).toFixed(1)}` : "" });

      const [nx, ny] = project([west, north]);
      set(circuitName, { x: nx.toFixed(1), y: (ny - 18).toFixed(1) });

      const [px, py] = project(pitLane[Math.floor(pitLane.length / 2)]);
      set(pitName, { x: (px - 14).toFixed(1), y: (py + 4).toFixed(1) });
      show(pitName, lane >= 1);
    },
  };
}

// Suzuka on the chart. At ocean and regional scale it is a small cross with
// a leader to its name; close in, the circuit's centreline is inked as the
// reader scrolls, then the pit lane, then a tick at the start/finish line.

import { cutLine, tickAcross } from "./geometry.js";
import { pathOf, set, show, svg, text } from "./svg.js";

// Below this zoom the circuit is too small to draw: the cross stands for it.
const CLOSE_ZOOM = 10.5;
const CROSS = 5;

// About how wide a letter of the small spaced capitals is.
const LETTER = 7.4;

// Letters `node` (of `letters` characters) just beyond `at`, on the side
// away from `middle`; where that runs out of the frame, under `at` and
// kept inside it.
function letterOutside(node, letters, [x, y], [mx, my], frame, gap = 5) {
  const [dx, dy] = [x - mx, y - my];
  const length = Math.hypot(dx, dy) || 1;
  const [ux, uy] = [dx / length, dy / length];
  const width = letters * LETTER;
  let lx = x + ux * gap;
  let ly = y + uy * gap + 4;
  let anchor = ux >= 0 ? "start" : "end";
  if (anchor === "start" && lx + width > frame.width - 4) [lx, ly, anchor] = [frame.width - 4, y + 18, "end"];
  if (anchor === "end" && lx - width < 4) [lx, ly, anchor] = [4, y + 18, "start"];
  set(node, { x: lx.toFixed(1), y: ly.toFixed(1), "text-anchor": anchor });
}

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
  const lineName = svg("text", { class: "place place--small" }, circuit);
  text(circuitName, "Suzuka Circuit");
  text(pitName, "Pit lane");
  text(lineName, "Start/finish");

  const west = centreline.reduce((min, [lng]) => Math.min(min, lng), Infinity);
  const north = centreline.reduce((max, [, lat]) => Math.max(max, lat), -Infinity);

  return {
    draw(state, { project, zoom, frame }) {
      const close = state.circuit > 0 && zoom >= CLOSE_ZOOM;
      show(marker, !close);
      show(circuit, close);

      if (!close) {
        const [x, y] = project(point);
        set(cross, { d: `M${x - CROSS} ${y}H${x + CROSS}M${x} ${y - CROSS}V${y + CROSS}` });
        // The name up and to the left, or to the right where the frame's
        // edge would cut it.
        const side = x - 40 - "Suzuka Circuit".length * LETTER < 4 ? 1 : -1;
        set(leader, { d: pathOf([[x + side * 3, y - 3], [x + side * 30, y - 30], [x + side * 36, y - 30]]) });
        set(name, { x: (x + side * 40).toFixed(1), y: (y - 26).toFixed(1), "text-anchor": side > 0 ? "start" : "end" });
        return;
      }

      // The centreline over the first 80 % of the drawing, the pit lane over
      // the rest.
      const lap = Math.min(1, state.circuit / 0.8);
      // (Rounded: 0.2 / 0.2 falls a hair short of 1 in floating point.)
      const lane = Math.round(Math.max(0, (state.circuit - 0.8) / 0.2) * 1e6) / 1e6;

      set(track, { d: pathOf(cutLine(centreline, lap).map(project)) });
      set(pit, { d: lane > 0 ? pathOf(cutLine(pitLane, lane).map(project)) : "" });

      // The start/finish line: a tick square to the track, and its name
      // beyond the tick's end away from the circuit's middle.
      const middle = project(point);
      const away = (end) => Math.hypot(end[0] - middle[0], end[1] - middle[1]);
      const ends = tickAcross(project(startFinish), project(centreline[1]), 9);
      const [inner, outer] = away(ends[0]) > away(ends[1]) ? [ends[1], ends[0]] : ends;
      set(tick, { d: lap >= 1 ? pathOf([inner, outer]) : "" });
      show(lineName, lap >= 1);
      letterOutside(lineName, "Start/finish".length, outer, middle, frame);

      const [nx, ny] = project([west, north]);
      set(circuitName, { x: nx.toFixed(1), y: (ny - 18).toFixed(1) });

      // The pit lane's name on its outer side, past the line towards the
      // pit exit, clear of the start/finish line's.
      letterOutside(pitName, "Pit lane".length, project(pitLane[Math.floor(pitLane.length * 0.8)]), middle, frame, 12);
      show(pitName, lane >= 1);
    },
  };
}

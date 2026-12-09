// Suzuka on the chart. At ocean and regional scale it is a small cross with
// a leader to its name; close in, the circuit's centreline is inked as the
// reader scrolls, then the pit lane, then a tick at the start/finish line.

import { cutLine, tickAcross } from "./geometry.js";
import { onSheet, placeLabel } from "./labels.js";
import { pathOf, set, show, svg, text } from "./svg.js";

// Below this zoom the circuit is too small to draw: the cross stands for it.
const CLOSE_ZOOM = 10.5;
const CROSS = 5;

// About how wide a letter of the small spaced capitals is.
const LETTER = 7.4;

// Places for a label beside a point: out from the circuit's middle first,
// then round the point.
function besideOutside([x, y], [mx, my]) {
  const right = x >= mx;
  const lower = y >= my;
  const side = (r) => ({ dx: r ? 7 : -7, anchor: r ? "start" : "end" });
  return [
    { ...side(right), dy: 4 },
    { ...side(right), dy: lower ? 17 : -9 },
    { ...side(!right), dy: lower ? 17 : -9 },
    { ...side(right), dy: lower ? -9 : 17 },
    { ...side(!right), dy: lower ? -9 : 17 },
    { ...side(!right), dy: 4 },
  ];
}

// Letters `node` (of `letters` characters) at the first clear place beside
// `at`, off the circuit's line and the labels placed before it.
function letterBeside(node, letters, at, middle, frame, taken, paths) {
  const place = placeLabel(at, letters * LETTER, besideOutside(at, middle), frame, taken, paths);
  set(node, { x: (at[0] + place.dx).toFixed(1), y: (at[1] + place.dy).toFixed(1), "text-anchor": place.anchor });
  return place.box;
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
      // (Children shown on their own would show through a hidden group.)
      if (!close) [lineName, pitName].forEach((node) => show(node, false));

      if (!close) {
        const [x, y] = project(point);
        set(cross, { d: `M${x - CROSS} ${y}H${x + CROSS}M${x} ${y - CROSS}V${y + CROSS}` });
        // The name up and to the left, or, where the frame's edge would cut
        // it, to the right: down, over the sea south of the circuit (up is
        // Honshu, where the country is lettered), unless the closest
        // approach runs down from the circuit there.
        const side = x - 40 - "Suzuka Circuit".length * LETTER < 4 ? 1 : -1;
        const rise = side < 0 || state.approach ? 1 : -1;
        set(leader, { d: pathOf([[x + side * 3, y - rise * 3], [x + side * 30, y - rise * 30], [x + side * 36, y - rise * 30]]) });
        set(name, { x: (x + side * 40).toFixed(1), y: (y - rise * 30 + 4).toFixed(1), "text-anchor": side > 0 ? "start" : "end" });
        return;
      }

      // The centreline over the first 80 % of the drawing, the pit lane over
      // the rest.
      const lap = Math.min(1, state.circuit / 0.8);
      // (Rounded: 0.2 / 0.2 falls a hair short of 1 in floating point.)
      const lane = Math.round(Math.max(0, (state.circuit - 0.8) / 0.2) * 1e6) / 1e6;

      const line = cutLine(centreline, lap).map(project);
      const pitLine = lane > 0 ? cutLine(pitLane, lane).map(project) : [];
      set(track, { d: pathOf(line) });
      set(pit, { d: pitLine.length ? pathOf(pitLine) : "" });

      // The start/finish line: a tick square to the track, and its name
      // beside the tick's end away from the circuit's middle, off the lines.
      const middle = project(point);
      const away = (end) => Math.hypot(end[0] - middle[0], end[1] - middle[1]);
      const ends = tickAcross(project(startFinish), project(centreline[1]), 9);
      const [inner, outer] = away(ends[0]) > away(ends[1]) ? [ends[1], ends[0]] : ends;
      set(tick, { d: lap >= 1 ? pathOf([inner, outer]) : "" });
      show(lineName, lap >= 1 && onSheet(outer, frame));
      const lineBox = letterBeside(lineName, "Start/finish".length, outer, middle, frame, [], [line, pitLine]);

      const [nx, ny] = project([west, north]);
      set(circuitName, { x: nx.toFixed(1), y: (ny - 18).toFixed(1) });

      // The pit lane's name beside it, past the line towards the pit exit,
      // clear of the start/finish line's.
      const pitAt = project(pitLane[Math.floor(pitLane.length * 0.8)]);
      letterBeside(pitName, "Pit lane".length, pitAt, middle, frame, [lineBox], [line, pitLine]);
      show(pitName, lane >= 1 && onSheet(pitAt, frame));
    },
  };
}

// The storm on the chart: the JTWC best track plotted in pencil and inked
// fix by fix, a date stamp at each 00 UTC fix, the 34, 50 and 64-kt wind
// rings at the current fix, the storm's symbol at the head of the ink, the
// JMA's milestones (its own series, drawn and lettered apart) and a readout
// of the current fix.

import { windRing } from "./geometry.js";
import { dateStamps, formatJst, formatUtc, stateAt } from "./track.js";
import { isClear, leaderTo, placeColumn, placeLabel } from "./labels.js";
import { drawOn, pathOf, pool, set, show, svg, text } from "./svg.js";
import { display, figure } from "../units.js";

// Each wind's ring and its label. The labels sit as a contour's do, each
// where its ring crosses one ray from the centre (an index into the ring's
// 96 steps, clockwise from north), on a paper halo: to the south-east, or
// failing that to the south-west, north-west or north-east, wherever they
// keep off the track, its stamps and the frame's edge. Where no ray will
// do, they stand in a column east of the rings, as near level with the
// centre as keeps them clear, each with a leader from its own point of the
// ring (north-east, east, south-east).
const RAYS = [37, 60, 84, 12];
const MIN_GAP = 13;
const WINDS = [
  { key: "radii_34_nm", kt: 34, name: "34 kt", at: 12 },
  { key: "radii_50_nm", kt: 50, name: "50 kt", at: 24 },
  { key: "radii_64_nm", kt: 64, name: "64 kt · JTWC 1-min winds", at: 36 },
];

const STAMP_OFFSET = 11;
// About how wide a letter of the chart's 11px lettering is, to keep labels
// inside the frame.
const LETTER = 6.4;
const LABEL_STEP = 15;

export function createStorm({ sheet, notes, fixes, milestones }) {
  const layer = svg("g", { class: "storm" }, sheet);
  const plotLine = svg("path", { class: "plot" }, layer);
  const plotFixes = pool(layer, (parent) => svg("circle", { class: "plot", r: 1.75 }, parent));
  const inkLine = svg("path", { class: "track" }, layer);
  const inkFixes = pool(layer, (parent) => svg("circle", { class: "fix" }, parent));

  const ringGroup = svg("g", { class: "rings" }, layer);
  const rings = WINDS.map((wind, index) => ({
    ...wind,
    path: svg("path", { class: `ring ring--${wind.kt}`, pathLength: 1, "stroke-dasharray": "1 1" }, ringGroup),
    leader: svg("path", { class: "leader" }, ringGroup),
    label: svg("text", { class: "ring-label on-water", "dominant-baseline": "middle" }, ringGroup),
    index,
  }));
  rings.forEach((ring) => text(ring.label, ring.name));

  const stamps = pool(layer, (parent) => svg("text", { class: "stamp on-water" }, parent));
  const jmaGroup = svg("g", { class: "jma-series" }, layer);
  // Lettered below and to the left of their squares, on the side of the
  // track away from its date stamps and the wind labels, starting on two
  // staggered rows so that milestones close together keep their labels
  // apart. Where the frame's edge or a wind label is in the way, they move
  // to the right or a row down (`labels.js`), so that no JMA label ever
  // runs into the JTWC series.
  const jma = milestones.map((milestone, index) => {
    const rows = [0, 1, 2, 3].map((row) => 28 + ((index % 2) + row) * 15);
    const places = rows.flatMap((dy) => [
      { dx: -13, dy, anchor: "end" },
      { dx: 13, dy, anchor: "start" },
    ]);
    const group = svg("g", { class: milestone.id === "landfall" ? "jma-milestone jma-milestone--landfall" : "jma-milestone" }, jmaGroup);
    const leader = svg("path", { class: "jma-leader" }, group);
    svg("rect", { class: "jma", width: 7, height: 7, x: -3.5, y: -3.5 }, group);
    const label = svg("text", { class: "jma-label on-water" }, group);
    const name = `JMA: ${milestone.label}`;
    text(label, name);
    return { t: Date.parse(milestone.time), group, leader, label, places, width: name.length * LETTER, position: [milestone.lng, milestone.lat] };
  });

  const symbol = svg("g", { class: "cyclone-symbol" }, layer);
  svg("path", { class: "cyclone", d: "M0 -5C-6 -5 -10.5 -8.5 -9.5 -15M0 5C6 5 10.5 8.5 9.5 15" }, symbol);
  svg("circle", { class: "cyclone__eye", r: 5 }, symbol);

  const readout = document.createElement("div");
  readout.className = "readout";
  readout.hidden = true;
  readout.innerHTML =
    '<span class="readout__time"></span><span class="readout__utc"></span>' +
    '<span class="readout__row" data-row="wind"></span><span class="readout__row" data-row="pressure"></span>' +
    '<span class="readout__agency">JTWC best track</span>';
  notes.appendChild(readout);
  const readoutParts = {
    time: readout.querySelector(".readout__time"),
    utc: readout.querySelector(".readout__utc"),
    wind: readout.querySelector('[data-row="wind"]'),
    pressure: readout.querySelector('[data-row="pressure"]'),
  };

  const stampsByIndex = dateStamps(fixes);
  const ringCache = new Map();
  let ringFix = -1;
  let readoutKey = "";

  function ringsOf(index) {
    if (!ringCache.has(index)) {
      const fix = fixes[index];
      ringCache.set(index, WINDS.map((wind) => windRing(fix.position, fix[wind.key])));
    }
    return ringCache.get(index);
  }

  function drawStamps(project, plottedIndex, inkIndex) {
    const visible = stampsByIndex.filter(({ index }) => index <= plottedIndex);
    const nodes = stamps(visible.length);

    const boxes = [];

    visible.forEach(({ index, label }, i) => {
      const [x, y] = project(fixes[index].position);
      const [px, py] = project(fixes[Math.max(0, index - 1)].position);
      const [nx, ny] = project(fixes[Math.min(fixes.length - 1, index + 1)].position);
      const length = Math.hypot(nx - px, ny - py) || 1;
      // On the right-hand side of the track's direction: north of it while
      // it runs west, east of it once it turns north.
      const normal = [-(ny - py) / length, (nx - px) / length];
      const anchor = normal[0] > 0.35 ? "start" : normal[0] < -0.35 ? "end" : "middle";

      const sx = x + normal[0] * STAMP_OFFSET;
      const sy = y + normal[1] * STAMP_OFFSET + (normal[1] > 0.35 ? 8 : normal[1] < -0.35 ? 0 : 4);
      set(nodes[i], {
        x: sx.toFixed(1),
        y: sy.toFixed(1),
        "text-anchor": anchor,
        class: index <= inkIndex ? "stamp on-water" : "stamp stamp--pencil on-water",
      });
      text(nodes[i], label);

      const width = label.length * LETTER;
      const left = anchor === "start" ? sx : anchor === "end" ? sx - width : sx - width / 2;
      boxes.push({ left, right: left + width, top: sy - 10, bottom: sy + 3 });
    });

    return boxes;
  }

  // The labels' boxes on one ray, if the rings cross it far enough apart and
  // the labels are clear there.
  function contourOn(ray, drawn, screen, frame, taken, paths) {
    const boxes = [];
    let previous = null;

    for (const ring of drawn) {
      const [x, y] = screen.get(ring)[ray];
      if (previous !== null && Math.abs(y - previous) < MIN_GAP) return null;
      previous = y;

      const width = ring.name.length * LETTER;
      const east = ray < 48;
      const left = east ? x + 5 : x - 5 - width;
      const box = { left, right: left + width, top: y - 4, bottom: y + 10, x: east ? x + 5 : x - 5, y: y + 3, anchor: east ? "start" : "end" };
      if (!isClear(box, frame, [...taken, ...boxes], paths)) return null;
      boxes.push(box);
    }

    return boxes;
  }

  function drawRings(project, index, frame, reducedMotion, visible, taken, paths) {
    const geo = visible && index >= 0 ? ringsOf(index) : [null, null, null];
    const changed = index !== ringFix;
    ringFix = index;

    const center = index >= 0 ? project(fixes[index].position) : [0, 0];
    const drawn = rings.filter((ring) => geo[ring.index]);
    const screen = new Map(drawn.map((ring) => [ring, geo[ring.index].map(project)]));
    const contour = RAYS.reduce((found, ray) => found ?? contourOn(ray, drawn, screen, frame, taken, paths), null);
    const east = Math.max(center[0], ...drawn.map((ring) => Math.max(...screen.get(ring).map(([x]) => x))));
    const column = contour
      ? null
      : placeColumn([east + 18, center[1]], drawn.map((ring) => ring.name.length * LETTER), LABEL_STEP, frame, taken, paths);
    const boxes = [];

    rings.forEach((ring) => {
      const points = screen.get(ring);
      show(ring.path, Boolean(points));
      show(ring.leader, Boolean(points));
      show(ring.label, Boolean(points));
      if (!points) return;

      set(ring.path, { d: `${pathOf(points)}Z` });
      if (changed) drawOn(ring.path, reducedMotion);

      if (contour) {
        const box = contour[drawn.indexOf(ring)];
        set(ring.leader, { d: "" });
        set(ring.label, { x: box.x.toFixed(1), y: box.y.toFixed(1), "text-anchor": box.anchor });
        boxes.push(box);
        return;
      }

      // Where no place in the column is clear either, the labels stand level
      // with the centre regardless.
      const order = drawn.indexOf(ring);
      const columnX = column ? column.x : Math.min(east + 18, frame.width - 160);
      const labelY = column ? column.boxes[order].y : center[1] + (order - (drawn.length - 1) / 2) * LABEL_STEP;
      const [lx, ly] = points[ring.at];
      set(ring.leader, { d: pathOf([[lx, ly], [columnX - 5, labelY]]) });
      set(ring.label, { x: columnX.toFixed(1), y: labelY.toFixed(1), "text-anchor": "start" });
      boxes.push({ left: columnX, right: columnX + ring.name.length * LETTER, top: labelY - 7, bottom: labelY + 7 });
    });

    return boxes;
  }

  function drawReadout(fix, visible, units) {
    readout.hidden = !visible || !fix;
    if (readout.hidden) return;

    const key = `${fix.t}|${units}`;
    if (key === readoutKey) return;
    readoutKey = key;

    text(readoutParts.time, formatJst(fix.t));
    text(readoutParts.utc, formatUtc(fix.t));
    text(readoutParts.wind, `Max wind ${display(figure(fix.wind_kt, "kt"), units)}`);
    text(
      readoutParts.pressure,
      fix.pressure_mb ? `Pressure ${display(figure(fix.pressure_mb, "hPa"), units)}` : "",
    );
  }

  return {
    // `state` is the plan's (`../story/plan.js`); `project` maps [lng, lat]
    // to [x, y] on the sheet.
    draw(state, { project, frame, units, reducedMotion }) {
      const plotted = stateAt(fixes, state.plotted);
      const inked = state.inked === null ? null : stateAt(fixes, state.inked);
      const current = inked ?? plotted;
      const inkIndex = inked ? inked.index : -1;

      const plottedPoints = plotted.path.map(project);
      set(plotLine, { d: pathOf(plottedPoints) });
      plotFixes(plotted.index + 1).forEach((node, index) => {
        const [x, y] = project(fixes[index].position);
        set(node, { cx: x.toFixed(1), cy: y.toFixed(1) });
      });

      const inkedPoints = inked ? inked.path.map(project) : [];
      set(inkLine, { d: inked ? pathOf(inkedPoints) : "" });
      inkFixes(inkIndex + 1).forEach((node, index) => {
        const fix = fixes[index];
        const [x, y] = project(fix.position);
        const day = new Date(fix.t).getUTCHours() === 0;
        set(node, { cx: x.toFixed(1), cy: y.toFixed(1), r: day ? 3.25 : 2.25, class: day ? "fix fix--day" : "fix" });
      });

      const paths = [plottedPoints, inkedPoints];
      const taken = drawStamps(project, plotted.index, inkIndex);
      taken.push(...drawRings(project, current.index, frame, reducedMotion, state.rings, taken, paths));

      show(symbol, Boolean(current.head));
      if (current.head) {
        const [x, y] = project(current.head);
        set(symbol, { transform: `translate(${x.toFixed(1)} ${y.toFixed(1)})` });
      }

      const reached = state.inked ?? state.plotted;
      jma.forEach(({ t, group, leader, label, places, width, position }) => {
        show(group, t <= reached);
        if (t > reached) return;
        const [x, y] = project(position);
        const place = placeLabel([x, y], width, places, frame, taken, paths);
        taken.push(place.box);
        set(group, { transform: `translate(${x.toFixed(1)} ${y.toFixed(1)})` });
        const { from, to } = leaderTo([x, y], place);
        set(leader, { d: pathOf([from, to]) });
        set(label, { x: place.dx.toFixed(1), y: place.dy, "text-anchor": place.anchor });
      });

      drawReadout(current.fix, state.readout, units);
    },

    // The figures in the readout follow the reader's units.
    refresh() {
      readoutKey = "";
    },
  };
}

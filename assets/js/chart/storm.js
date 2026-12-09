// The storm on the chart: the JTWC best track plotted in pencil and inked
// fix by fix, a date stamp at each 00 UTC fix, the 34, 50 and 64-kt wind
// rings at the current fix, the storm's symbol at the head of the ink, the
// JMA's milestones (its own series, drawn and lettered apart), a readout
// of the current fix and, where the plan asks, the legend's note on what the
// rings are, set beside their labels.

import { windRing } from "./geometry.js";
import { dateStamps, fixStamps, readout as readoutAt, stateAt } from "./track.js";
import { isClear, leaderTo, noteSpot, onSheet, placeLabel, ringLabelSpot } from "./labels.js";
import { drawOn, pathOf, pool, set, show, svg, text } from "./svg.js";
import { display, figure } from "../units.js";

// Each wind's ring and its label. The labels are lettered on the rings'
// own lines, as a chart letters its isobars: on a knockout of the sheet
// beneath, at the first of the preferred points (an index into the ring's
// 96 steps, clockwise from north: east-south-east, then south-east,
// north-east and south) whose label stays inside the frame, off the track,
// its stamps and the other rings, else on whatever arc of the ring is in
// the frame. The outermost ring drawn names the agency and its averaging.
const RAYS = [28, 40, 16, 48, 4];
const WINDS = [
  { key: "radii_34_nm", kt: 34, name: "34 kt" },
  { key: "radii_50_nm", kt: 50, name: "50 kt" },
  { key: "radii_64_nm", kt: 64, name: "64 kt" },
];
const AGENCY = " · JTWC 1-min winds";

const STAMP_OFFSET = 11;
// From this zoom on every fix is stamped with its day and time in JST.
const TIMES_ZOOM = 6.5;
// About how wide a letter of the chart's 11px lettering is, to keep labels
// inside the frame.
const LETTER = 6.4;

export function createStorm({ sheet, notes, fixes, milestones, ringNote = null }) {
  const layer = svg("g", { class: "storm" }, sheet);
  const plotLine = svg("path", { class: "plot" }, layer);
  const plotFixes = pool(layer, (parent) => svg("circle", { class: "plot", r: 1.75 }, parent));
  const inkLine = svg("path", { class: "track" }, layer);
  const inkFixes = pool(layer, (parent) => svg("circle", { class: "fix" }, parent));

  const ringGroup = svg("g", { class: "rings" }, layer);
  const rings = WINDS.map((wind, index) => ({
    ...wind,
    path: svg("path", { class: `ring ring--${wind.kt}`, pathLength: 1, "stroke-dasharray": "1 1" }, ringGroup),
    index,
  }));
  // The labels above every ring, so that a knockout hides only its own
  // ring's line and the others' beneath it.
  rings.forEach((ring) => {
    ring.lettering = svg("g", { class: "ring-lettering" }, ringGroup);
    ring.knockout = svg("rect", { class: "knockout", height: 14, rx: 0 }, ring.lettering);
    ring.label = svg("text", { class: "ring-label", "text-anchor": "middle", "dominant-baseline": "central" }, ring.lettering);
  });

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
  // (Each line holds a space until it is filled, so the readout measures
  // its full height before the storm is drawn.)
  readout.innerHTML =
    '<span class="readout__time">&nbsp;</span><span class="readout__utc">&nbsp;</span>' +
    '<span class="readout__row" data-row="wind">&nbsp;</span><span class="readout__row" data-row="pressure">&nbsp;</span>' +
    '<span class="readout__agency">JTWC best track</span><span class="readout__fix">&nbsp;</span>';
  notes.appendChild(readout);
  const readoutParts = {
    time: readout.querySelector(".readout__time"),
    utc: readout.querySelector(".readout__utc"),
    wind: readout.querySelector('[data-row="wind"]'),
    pressure: readout.querySelector('[data-row="pressure"]'),
    fix: readout.querySelector(".readout__fix"),
  };

  // The legend's note on the rings, printed again beside their labels: its
  // figures follow the reader's units as the legend's do.
  const note = ringNote?.cloneNode(true) ?? null;
  if (note) {
    note.className = "ring-note";
    note.removeAttribute("data-rings-note");
    note.hidden = true;
    notes.appendChild(note);
  }
  let noteSize = null;

  const dayStamps = dateStamps(fixes);
  const timeStamps = fixStamps(fixes);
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

  function drawStamps(project, plottedIndex, inkIndex, zoom) {
    const visible = (zoom >= TIMES_ZOOM ? timeStamps : dayStamps).filter(({ index }) => index <= plottedIndex);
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

  // Each drawn ring, lettered on its own line (`ringLabelSpot`).
  function drawRings(project, index, frame, reducedMotion, visible, taken, paths, isWater) {
    const geo = visible && index >= 0 ? ringsOf(index) : [null, null, null];
    const changed = index !== ringFix;
    ringFix = index;

    const drawn = rings.filter((ring) => geo[ring.index]);
    const screen = new Map(drawn.map((ring) => [ring, geo[ring.index].map(project)]));
    const boxes = [];

    rings.forEach((ring) => {
      const points = screen.get(ring);
      show(ring.path, Boolean(points));
      if (!points) {
        show(ring.lettering, false);
        return;
      }

      set(ring.path, { d: `${pathOf(points)}Z` });
      if (changed) drawOn(ring.path, reducedMotion);

      // The first ring lettered also names the agency, where it fits.
      const others = drawn.filter((other) => other !== ring).map((other) => screen.get(other));
      const find = (name) =>
        ringLabelSpot(points, name.length * LETTER, frame, { rays: RAYS, taken: [...taken, ...boxes], paths: [...paths, ...others] });
      let name = boxes.length === 0 ? ring.name + AGENCY : ring.name;
      let spot = find(name);
      if (!spot && name !== ring.name) spot = find((name = ring.name));

      show(ring.lettering, Boolean(spot));
      if (!spot) return;

      text(ring.label, name);
      set(ring.label, { x: spot.x.toFixed(1), y: spot.y.toFixed(1) });
      set(ring.knockout, {
        x: spot.box.left.toFixed(1),
        y: spot.box.top.toFixed(1),
        width: (spot.box.right - spot.box.left).toFixed(1),
        class: isWater(spot) ? "knockout knockout--water" : "knockout",
      });
      boxes.push(spot.box);
    });

    return boxes;
  }

  // The note beside the first ring lettered (the one that names the agency),
  // else in a corner of the band, clear of what is drawn; else not set.
  function drawRingNote(shown, anchor, frame, band, taken, paths) {
    if (!note) return null;
    note.hidden = !shown;
    if (!shown) return null;

    if (!noteSize || noteSize.frame !== frame.width) {
      note.style.visibility = "hidden";
      noteSize = { width: note.offsetWidth, height: note.offsetHeight, frame: frame.width };
      note.style.visibility = "";
    }
    const spot = noteSpot(anchor, noteSize, frame, band, taken, paths);
    note.hidden = !spot;
    if (!spot) return null;
    note.style.transform = `translate(${spot.left.toFixed(0)}px, ${spot.top.toFixed(0)}px)`;
    return spot;
  }

  // The chart's time, and the values of the fix it has reached.
  function drawReadout(fix, time, visible, units) {
    readout.hidden = !visible || !fix;
    if (readout.hidden) return;

    const lines = readoutAt(time, fix);
    const key = `${lines.time}|${fix.t}|${units}`;
    if (key === readoutKey) return;
    readoutKey = key;

    text(readoutParts.time, lines.time);
    text(readoutParts.utc, lines.utc);
    text(readoutParts.fix, lines.fix);
    text(readoutParts.wind, `Max wind ${display(figure(fix.wind_kt, "kt"), units)}`);
    text(
      readoutParts.pressure,
      fix.pressure_mb ? `Pressure ${display(figure(fix.pressure_mb, "hPa"), units)}` : "",
    );
  }

  return {
    // `state` is the plan's (`../story/plan.js`); `project` maps [lng, lat]
    // to [x, y] on the sheet.
    draw(state, { project, frame, band, covered = [], zoom, units, reducedMotion, isWater = () => true, drawn = { taken: [], paths: [] } }) {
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

      // What was drawn before the storm (the closest approach) is kept
      // clear of too, but stays the earlier layer's.
      const prior = { taken: [...drawn.taken], paths: [...drawn.paths] };
      const paths = [plottedPoints, inkedPoints];
      const taken = drawStamps(project, plotted.index, inkIndex, zoom);

      show(symbol, Boolean(current.head));
      if (current.head) {
        const [x, y] = project(current.head);
        set(symbol, { transform: `translate(${x.toFixed(1)} ${y.toFixed(1)})` });
      }

      const reached = state.inked ?? state.plotted;
      // Where the chart marks the places the storm struck, the JMA's
      // milestones stand aside.
      jma.forEach(({ t, group, leader, label, places, width, position }) => {
        const shown = t <= reached && t < (state.milestonesBefore ?? Infinity) && state.milestones !== false;
        show(group, shown);
        if (!shown) {
          // (A label or leader shown on its own would show through the group.)
          show(label, false);
          show(leader, false);
          return;
        }
        const [x, y] = project(position);
        const around = { taken: [...prior.taken, ...taken], paths: [...prior.paths, ...paths] };
        const place = placeLabel([x, y], width, places, frame, around.taken, around.paths);
        set(group, { transform: `translate(${x.toFixed(1)} ${y.toFixed(1)})` });
        // Where the chart is too crowded for a clear place, the mark stands
        // unlettered rather than lettered away from it or over other marks;
        // a mark off the sheet is not lettered at its edge.
        const lettered = onSheet([x, y], frame) && isClear(place.box, frame, around.taken, around.paths);
        show(leader, lettered);
        show(label, lettered);
        if (!lettered) return;
        taken.push(place.box);
        const { from, to } = leaderTo([x, y], place);
        set(leader, { d: pathOf([from, to]) });
        set(label, { x: place.dx.toFixed(1), y: place.dy, "text-anchor": place.anchor });
      });

      // The wind rings are lettered last: a milestone's label always finds
      // a place, and a ring's goes unlettered where none is clear.
      const ringBoxes = drawRings(project, current.index, frame, reducedMotion, state.rings, [...prior.taken, ...taken], [...prior.paths, ...paths], isWater);
      taken.push(...ringBoxes);

      drawReadout(current.fix, state.inked ?? state.plotted, state.readout, units);

      // (The readout, ruled in its corner, and on a phone the chapter's
      // notes over the chart, are kept clear of too.)
      const noteShown = Boolean(state.ringNote && state.rings && current.index >= 0);
      const readoutBox =
        noteShown && !readout.hidden
          ? { left: readout.offsetLeft, top: readout.offsetTop, right: readout.offsetLeft + readout.offsetWidth, bottom: readout.offsetTop + readout.offsetHeight }
          : null;
      const noted = drawRingNote(
        noteShown,
        ringBoxes[0] ?? null,
        frame,
        band ?? { top: 0, right: 0, bottom: 0, left: 0 },
        [...prior.taken, ...taken, ...covered, ...(readoutBox ? [readoutBox] : [])],
        [...prior.paths, ...paths],
      );
      if (noted) taken.push(noted);

      // What the storm holds of the sheet, for the layers lettered after it.
      drawn.taken.push(...taken);
      drawn.paths.push(...paths);
    },

    // The figures in the readout follow the reader's units, and the note
    // is measured again in them.
    refresh() {
      readoutKey = "";
      noteSize = null;
    },
  };
}

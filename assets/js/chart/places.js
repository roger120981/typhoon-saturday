// What the chart marks beside the storm: its closest approach to the
// circuit, drawn as a dimension line once the chart reaches it (chapter 3),
// the weather stations of chapter 3's records, Yokkaichi and Hakone, and
// the places it struck (chapter 4): the landfall on the Izu Peninsula,
// Hakone's record rain, and on the Chikuma the Tategahana gauge and the
// levee breach at Hoyasu. Landfall and breach are in red; a position the
// `places` layer gives as approximate says so in its label.
//
// The approach is our estimate (the `closest_approach` map layer): the line
// runs from the circuit to the storm's centre on the JTWC track at that
// moment, lettered with the distance in the reader's units and marked as an
// estimate. On a wide chart the lettering runs along the line; on a narrow
// one, where it would cross the circuit's name and the track, it is a level
// callout of two lines on a leader from the line's middle.

import { display, figure } from "../units.js";
import { isClear, LINE, leaderTo, placeLabel } from "./labels.js";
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

// The dimension line from `a` to `b` and the middles of its two lines of
// lettering (`above` and `below` px long), centred on it: the band other
// labels keep clear of. Pure.
export function approachBand(a, b, above, below) {
  const angle = (readableAngle(a, b) * Math.PI) / 180;
  const [ux, uy] = [Math.cos(angle), Math.sin(angle)];
  const [nx, ny] = [-uy, ux];
  const [mx, my] = [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2];
  const along = (offset, width) => {
    const [cx, cy] = [mx + nx * offset, my + ny * offset];
    const round = (v) => Math.round(v * 10) / 10 + 0;
    return [
      [round(cx - (ux * width) / 2), round(cy - (uy * width) / 2)],
      [round(cx + (ux * width) / 2), round(cy + (uy * width) / 2)],
    ];
  };
  return [[a, b], along(-10, above), along(10, below)];
}

// Below this chart width the approach is lettered as a callout.
const CALLOUT_WIDTH = 600;

export function approachLettering(frame) {
  return frame.width < CALLOUT_WIDTH ? "callout" : "along";
}

// Where the callout (`lines` lines, `width` px wide) goes from the line's
// middle: on the first row, below it then above it and further out, at the
// place along the row nearest the middle that is clear. Else as a label
// goes (`placeLabel`), centred below the middle.
const ROWS = [44, -36, 76, -68, 108, -100];
const STEP = 8;

export function approachCallout([mx, my], width, frame, taken = [], paths = [], lines = 2) {
  const half = width / 2;
  const centres = [];
  for (let x = half + 4; x <= frame.width - half - 4; x += STEP) centres.push(x);
  centres.sort((a, b) => Math.abs(a - mx) - Math.abs(b - mx));

  for (const row of ROWS) {
    // A row above the line rises by the lines below its first.
    const dy = row < 0 ? row - (lines - 1) * LINE : row;
    for (const x of centres) {
      const spot = placeLabel([mx, my], width, [{ dx: x - mx, dy, anchor: "middle" }], frame, taken, paths, lines);
      if (isClear(spot.box, frame, taken, paths)) return spot;
    }
  }
  return placeLabel([mx, my], width, [{ dx: 0, dy: ROWS[0], anchor: "middle" }], frame, taken, paths, lines);
}

function createApproach(layer, { from, to, time, track = [] }) {
  const group = svg("g", { class: "approach" }, layer);
  const line = svg("path", { class: "dimension", pathLength: 1, "stroke-dasharray": "1 1" }, group);
  const ticks = svg("path", { class: "dimension-tick" }, group);
  const label = svg("g", { class: "dimension-label" }, group);
  const above = svg("text", { "text-anchor": "middle", y: -6 }, label);
  const below = svg("text", { "text-anchor": "middle", y: 14, class: "dimension-note" }, label);
  const callout = svg("g", { class: "dimension-label dimension-callout" }, group);
  const leader = svg("path", { class: "leader" }, callout);
  const first = svg("text", {}, callout);
  let inked = false;
  let units = null;

  return {
    draw(state, { project, frame, reducedMotion, units: system, drawn }) {
      const visible = state.approach && state.time >= time;
      show(group, visible);
      if (!visible) {
        // (A lettering shown on its own would show through the group.)
        show(label, false);
        show(callout, false);
        inked = false;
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

      if (units !== system) {
        units = system;
        text(above, `Closest approach, about ${display(figure("190", "km"), system)}`);
        text(below, "our estimate, about 16:20 JST");
      }

      // The storm, lettered after the line, keeps its labels off it.
      const along = approachLettering(frame) === "along";
      show(label, along);
      show(callout, !along);
      if (along) {
        set(label, { transform: `translate(${mx.toFixed(1)} ${my.toFixed(1)}) rotate(${readableAngle(a, b).toFixed(1)})` });
        drawn.paths.push(...approachBand(a, b, above.textContent.length * LETTER, below.textContent.length * LETTER));
      } else {
        // Two lines, or where they find no clear place, three narrower ones
        // (the time's zone is in the legend).
        // (The storm is drawn after the line, but its track runs where it
        // runs: the callout keeps off all of it.)
        const distance = display(figure("190", "km"), system);
        const wordings = [
          [`Closest approach, about ${distance}`, "our estimate, about 16:20 JST"],
          ["Closest approach,", `about ${distance},`, "our estimate, about 16:20"],
        ];
        const avoid = [...drawn.paths, [a, b], track.map(project)];
        const fit = (lines) =>
          approachCallout([mx, my], Math.max(...lines.map((line) => line.length)) * LETTER, frame, drawn.taken, avoid, lines.length);
        let lines = wordings[0];
        let place = fit(lines);
        if (!isClear(place.box, frame, drawn.taken, avoid)) {
          const narrower = fit(wordings[1]);
          if (isClear(narrower.box, frame, drawn.taken, avoid)) [lines, place] = [wordings[1], narrower];
        }

        const x = (mx + place.dx).toFixed(1);
        set(first, { x, y: (my + place.dy).toFixed(1), "text-anchor": place.anchor });
        first.replaceChildren(
          ...lines.map((line, index) => {
            const span = svg("tspan", { x, dy: index === 0 ? 0 : LINE });
            if (index === lines.length - 1) span.setAttribute("class", "dimension-note");
            span.textContent = line;
            return span;
          }),
        );
        const below = place.box.top > my;
        const { from: start, to: end } =
          place.anchor === "middle"
            ? { from: [0, below ? 4 : -4], to: [0, below ? place.box.top - my - 2 : place.box.bottom - my + 2] }
            : leaderTo([mx, my], place);
        set(leader, { d: `M${(mx + start[0]).toFixed(1)} ${(my + start[1]).toFixed(1)}L${(mx + end[0]).toFixed(1)} ${(my + end[1]).toFixed(1)}` });
        drawn.paths.push([a, b]);
        drawn.taken.push(place.box);
      }

      if (!inked) {
        inked = true;
        drawOn(line, reducedMotion, 900);
      }
    },
  };
}

// The places of chapter 4, by their id in the `places` layer. Hakone's
// figure is its Saturday total in the hakone_rain_10min series.
const STRUCK = {
  // (Its time already says "about": its label does not hedge twice.)
  landfall_izu: { mark: "square", warning: true, hedged: true, name: () => "Landfall, about 19:00 JST" },
  hakone_station: { mark: "dot", name: (units) => `Hakone, ${display(figure("922.5", "mm"), units)} on Saturday` },
  tategahana_gauge: { mark: "triangle", name: () => "Tategahana gauge" },
  hoyasu_levee_breach: { mark: "breach", warning: true, name: () => "Levee breach, Hoyasu" },
};

// The weather stations of chapter 3's records.
const STATIONS = {
  yokkaichi_station: { mark: "dot", name: () => "Yokkaichi weather station" },
  hakone_station: { mark: "dot", name: () => "Hakone weather station" },
};

// The places a chapter marks: `true` for those the storm struck (chapter
// 4), "stations" for the weather stations (chapter 3).
const SETS = { true: STRUCK, stations: STATIONS };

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

// A place's label in the set a chapter marks (`SETS`), or null for a place
// it does not mark.
export function placeName(id, set, approximate, units) {
  const spec = SETS[set]?.[id];
  if (!spec) return null;
  return spec.name(units) + (approximate && !spec.hedged ? " (approx.)" : "");
}

// A struck place's label, or null for a place chapter 4 does not mark.
export const struckName = (id, approximate, units) => placeName(id, true, approximate, units);

// About how wide a letter of the 11.5px lettering is.
const LETTER = 6.6;

function createStruck(layer, features) {
  const group = svg("g", { class: "struck" }, layer);
  // A mark for each place of each set (Hakone is in both).
  const places = Object.entries(SETS).flatMap(([set, specs]) =>
    features
      .filter((feature) => specs[feature.properties?.id])
      .map((feature) => {
        const spec = specs[feature.properties.id];
        const node = svg("g", { class: spec.warning ? "struck-place struck-place--warning" : "struck-place" }, group);
        MARKS[spec.mark](node);
        return {
          id: feature.properties.id,
          set,
          spec,
          node,
          label: svg("text", { class: "struck-label" }, group),
          position: feature.geometry.coordinates,
          approximate: feature.properties.approximate === true,
        };
      }),
  );

  return {
    draw(state, { project, frame, units, drawn = { taken: [], paths: [] } }) {
      // Each place is hidden by itself: a child shown as visible would
      // show through its hidden group.
      const taken = [...drawn.taken];
      for (const place of places) {
        if (String(state.places) !== place.set) {
          show(place.node, false);
          show(place.label, false);
          continue;
        }

        const [x, y] = project(place.position);
        const inFrame = x > 0 && y > 0 && x < frame.width && y < frame.height;
        show(place.node, inFrame);
        show(place.label, inFrame);
        if (!inFrame) continue;

        const name = placeName(place.id, place.set, place.approximate, units);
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

export function createPlaces({ sheet, approach, places, track = [] }) {
  const layer = svg("g", { class: "places" }, sheet);
  const parts = [];

  const line = approach?.features?.find((feature) => feature.properties?.id === "jtwc_line");
  if (line) {
    const [from, to] = line.geometry.coordinates;
    parts.push({ approach: true, ...createApproach(layer, { from, to, time: Date.parse(line.properties.time_utc), track }) });
  }

  if (places?.features) parts.push(createStruck(layer, places.features));

  // The approach is drawn before the storm, which keeps its labels off the
  // line's lettering; the places struck after it, clear of what it drew.
  return {
    approach: { draw: (state, env) => parts.filter((part) => part.approach).forEach((part) => part.draw(state, env)) },
    struck: { draw: (state, env) => parts.filter((part) => !part.approach).forEach((part) => part.draw(state, env)) },
  };
}

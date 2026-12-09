// The instrument records printed in the chapters' stages: Saturday's rain,
// pressure and wind at Yokkaichi (with Hakone's rain on the same scale) and
// the Chikuma's stated levels at Tategahana. Each is a plot on its
// figure's SVG; the figure's caption and text alternative are the page's.
//
// A record is inked up to the chart's time, as a pen would have drawn it:
// the line, the value reached so far at its head, the hairline of the
// chart's time, and the extremes once the chart has reached them. With
// reduced motion the plan sets the chart's time to the record's end, so it
// stands complete. Values and ticks read in the reader's units.

import { display, figure } from "../units.js";
import { lapAt, lapClock, parseLap } from "../chart/lap.js";
import { crosses } from "../chart/labels.js";
import { pathOf, set, show, svg, text } from "../chart/svg.js";
import { createPlot, linear } from "./plot.js";
import { axisTicks, cumulative, extreme, parseSeries, reached, upTo } from "./series.js";

const HOUR = 3_600_000;
const JST = 9 * HOUR;

const pad = (n) => String(n).padStart(2, "0");
const hourOf = (t) => new Date(t + JST).getUTCHours();
const clock = (t) => {
  const date = new Date(t + JST);
  return `${pad(date.getUTCHours())}:${pad(date.getUTCMinutes())}`;
};

const shown = (value, unit, units) => display(figure(value.toFixed(unit === "m" ? 2 : 1), unit), units);

// Hour ticks every `step` hours across the window; midnight names its day.
function timeTicks([from, to], step, x) {
  const ticks = [];
  const first = Math.ceil((from + JST) / (step * HOUR)) * step * HOUR - JST;
  for (let t = first; t <= to; t += step * HOUR) {
    const hour = hourOf(t);
    const day = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][new Date(t + JST).getUTCDay()];
    // The midnight that ends the window is its day's 24:00.
    const label = hour !== 0 || t === from ? `${pad(hour)}:00` : t === to ? "24:00" : `${day} 00:00`;
    ticks.push({ at: x(t), label });
  }
  return ticks;
}

// Where to letter a plot's rule (a planned level, say) `width` px long: above
// it at the left, below it there, or below or above it at the right end;
// the first place clear of the readings' line (`points`) and the `taken`
// boxes (the record's mark and label), or null where none is. `plot` is
// its left and right edges and the rule's `level`; a label of two `lines`
// stands on the rule from above, or hangs from it below. `y` is the first
// line's baseline. Pure.
const LINE = 12;

export function ruleLabelPlace({ left, right, level }, width, points, taken, lines = 1) {
  const above = level - 4 - LINE * (lines - 1);
  const below = level + 12;
  const places = [
    { x: left + 4, y: above, anchor: "start" },
    { x: left + 4, y: below, anchor: "start" },
    { x: right - 4, y: below, anchor: "end" },
    { x: right - 4, y: above, anchor: "end" },
  ];
  const boxOf = ({ x, y, anchor }) => {
    const start = anchor === "end" ? x - width : x;
    return { left: start, right: start + width, top: y - 9, bottom: y + 3 + LINE * (lines - 1) };
  };
  const overlaps = (a, b) => a.left < b.right && b.left < a.right && a.top < b.bottom && b.top < a.bottom;
  const clear = (box) => !crosses(box, points) && !taken.some((other) => overlaps(other, box));
  return places.find((place) => clear(boxOf(place))) ?? null;
}

// A label on the sheet: one or two lines of lettering on a paper knockout.
function lettering(parent, className) {
  const group = svg("g", { class: `rec-label ${className}` }, parent);
  const first = svg("text", {}, group);
  const second = svg("text", { dy: "1.2em" }, group);
  // The first line's length, measured once for each text it is given.
  const lengths = new Map();
  return {
    group,
    place(x, y, lines, anchor = "end") {
      show(group, true);
      set(group, { transform: `translate(${x.toFixed(1)} ${y.toFixed(1)})` });
      for (const node of [first, second]) set(node, { "text-anchor": anchor, x: 0 });
      text(first, lines[0] ?? "");
      text(second, lines[1] ?? "");
    },
    anchor(anchor) {
      for (const node of [first, second]) set(node, { "text-anchor": anchor });
    },
    width() {
      const line = first.textContent;
      if (!lengths.has(line)) lengths.set(line, first.getComputedTextLength());
      return lengths.get(line);
    },
    hide() {
      show(group, false);
    },
  };
}

// One line of a record: its points, a class, and its label at the head.
function trace(plot, className, labelClass) {
  const path = svg("path", { class: className }, plot.layer);
  const head = svg("circle", { class: `rec-head ${className}`, r: 2.25 }, plot.layer);
  const label = lettering(plot.layer, labelClass);
  return { path, head, label };
}

// The records' common frame: a window of time, a value domain, a plot.
function timeRecord(node, { window, step, unit, domain, count = 4, gutter = 0 }) {
  const plot = createPlot(node, { margin: gutter ? { right: gutter } : {} });
  let x = null;
  let y = null;
  let rulesKey = "";

  return {
    plot,
    scales: () => ({ x, y }),
    // Rules the plot again when its size or the reader's units change.
    layout(units) {
      const resized = plot.measure();
      const key = `${plot.width}x${plot.height}|${units}`;
      if (!resized && key === rulesKey) return false;
      rulesKey = key;
      x = linear(window, [plot.left(), plot.right()]);
      y = linear(domain, [plot.bottom(), plot.top()]);
      // A short plot takes fewer ticks, a line of lettering apart at least.
      const fits = Math.max(2, Math.min(count, Math.floor((plot.bottom() - plot.top()) / 16)));
      const ticks = axisTicks(domain, unit, units, { count: fits }).map(({ value, label }) => ({ at: y(value), label }));
      plot.rule(ticks, timeTicks(window, step, x), { yUnit: ticks.length ? unitLabel(unit, units) : "" });
      return true;
    },
    cursor(time) {
      plot.cursor(time > window[0] && time < window[1] ? x(time) : null);
    },
  };
}

const unitLabel = (unit, units) => (units === "us" ? { mm: "in", hPa: "inHg", "m/s": "mph", m: "ft" }[unit] : unit);

// Where to letter the heads of a record's lines: each above its head and to
// its left, in two lines where there is room above, else in one. Where two
// heads' labels would meet, the lowest head's label keeps its place and each
// one above stands clear of the one below it. A label ends no nearer the
// plot's left edge than its own length (`letter` px a character), so it
// stays clear of the axis's figures. A record's lines only rise to their
// heads (rain adds up), so above and to the left of a head is clear of its
// own line. Returns each head's place, in order; null for a head not yet
// drawn. Pure.
const LETTER = 6.2;
const GAP = 2;

export function headLabels(heads, { left, right, top }, { letter = LETTER } = {}) {
  const places = heads.map(() => null);
  const lowestFirst = heads.flatMap((head, i) => (head ? [i] : [])).sort((a, b) => heads[b].y - heads[a].y);
  // The top of the label placed below, which the next one keeps above.
  let ceiling = Infinity;
  for (const i of lowestFirst) {
    const { x, y, lines: [name, value] } = heads[i];
    const two = Math.min(y - 20, ceiling - GAP - 3 - LINE);
    const lines = two - 9 >= top ? [name, value] : [`${name} ${value}`];
    const baseline = lines.length === 2 ? two : Math.max(top + 9, Math.min(y - 6, ceiling - GAP - 3));
    const width = Math.max(...lines.map((line) => line.length)) * letter;
    places[i] = { x: Math.min(Math.max(left + width, x - 5), right), y: baseline, lines };
    ceiling = baseline - 9;
  }
  return places;
}

// Each line's head, and its label where `headLabels` puts it.
function placeHeads(plot, entries) {
  const heads = entries.map(({ line, points, lines }) => {
    const last = points.at(-1);
    show(line.head, Boolean(last));
    if (last) set(line.head, { cx: last[0].toFixed(1), cy: last[1].toFixed(1) });
    return last ? { x: last[0], y: last[1], lines } : null;
  });
  const places = headLabels(heads, { left: plot.left(), right: plot.right(), top: plot.top() });
  entries.forEach(({ line }, i) => {
    const place = places[i];
    if (place) line.label.place(place.x, place.y, place.lines);
    else line.label.hide();
  });
}

// Names in the plot's right-hand gutter, level with where each line ends,
// kept a line apart.
function gutterLabels(plot, entries) {
  const sorted = [...entries].sort((a, b) => a.y - b.y);
  let previous = -Infinity;
  for (const entry of sorted) {
    const y = Math.max(entry.y + 3.5, previous + 12);
    previous = y;
    entry.label.place(plot.right() + 5, y, [entry.text], "start");
  }
}

// -- Saturday's rain: Yokkaichi, near the circuit, and Hakone, on one scale --

function rainRecord(node, window, data) {
  const yokkaichi = cumulative(parseSeries(data.yokkaichi_rain_10min.series).points, ...window);
  const hakone = cumulative(parseSeries(data.hakone_rain_10min.series).points, ...window);
  const top = Math.max(...hakone.map(({ v }) => v), ...yokkaichi.map(({ v }) => v));
  const frame = timeRecord(node, { window, step: 6, unit: "mm", domain: [0, top * 1.22], count: 4 });
  const far = trace(frame.plot, "rec-pencil", "rec-label--pencil");
  const near = trace(frame.plot, "rec-ink", "rec-label--ink");

  return {
    draw(state, { units }) {
      frame.layout(units);
      const { x, y } = frame.scales();
      const time = state.time;
      const line = (points) => upTo(points, time).map(({ t, v }) => [x(t), y(v)]);
      const value = (points) => reached(points, time).at(-1)?.v ?? 0;

      const hakonePoints = line(hakone);
      set(far.path, { d: pathOf(hakonePoints) });
      const nearPoints = line(yokkaichi);
      set(near.path, { d: pathOf(nearPoints) });
      placeHeads(frame.plot, [
        { line: far, points: hakonePoints, lines: ["Hakone", shown(value(hakone), "mm", units)] },
        { line: near, points: nearPoints, lines: ["Yokkaichi, near the circuit", shown(value(yokkaichi), "mm", units)] },
      ]);

      frame.cursor(time);
    },
  };
}

// -- Pressure at Yokkaichi, its lowest marked once reached ------------------

function pressureRecord(node, window, data) {
  const points = parseSeries(data.yokkaichi_pressure_sea_level.series).points.filter(
    ({ t }) => t > window[0] && t <= window[1],
  );
  const low = extreme(points, "min");
  const high = extreme(points, "max");
  const span = high.v - low.v;
  const frame = timeRecord(node, {
    window,
    step: 6,
    unit: "hPa",
    domain: [low.v - span * 0.85, high.v + span * 0.1],
    count: 3,
  });
  const line = trace(frame.plot, "rec-ink", "rec-label--ink");
  const mark = svg("circle", { class: "rec-extreme", r: 3.5 }, frame.plot.layer);
  const markLabel = lettering(frame.plot.layer, "rec-label--ink");

  return {
    draw(state, { units }) {
      frame.layout(units);
      const { x, y } = frame.scales();
      const shownPoints = upTo(points, state.time).map(({ t, v }) => [x(t), y(v)]);
      set(line.path, { d: pathOf(shownPoints) });
      show(line.head, shownPoints.length > 0);
      if (shownPoints.length) set(line.head, { cx: shownPoints.at(-1)[0].toFixed(1), cy: shownPoints.at(-1)[1].toFixed(1) });
      line.label.hide();

      // Nothing of the record lies below its lowest point: the label goes
      // there, ending under it.
      const lowReached = state.time >= low.t;
      show(mark, lowReached);
      if (lowReached) {
        const [mx, my] = [x(low.t), y(low.v)];
        set(mark, { cx: mx.toFixed(1), cy: my.toFixed(1) });
        const below = Math.min(my + 13, frame.plot.bottom() - 4);
        markLabel.place(Math.max(frame.plot.left() + 90, mx + 4), below, [`Lowest, ${clock(low.t)}`]);
      } else {
        markLabel.hide();
      }
      frame.cursor(state.time);
    },
  };
}

// -- Wind at Yokkaichi: the gusts in ink, the 10-minute mean in pencil ------

function windRecord(node, window, data) {
  const inWindow = (series) => parseSeries(series).points.filter(({ t }) => t > window[0] && t <= window[1]);
  const gust = inWindow(data.yokkaichi_wind_gust.series);
  const mean = inWindow(data.yokkaichi_wind_mean.series);
  const strongest = extreme(gust, "max");
  const frame = timeRecord(node, {
    window,
    step: 6,
    unit: "m/s",
    domain: [0, strongest.v * 1.45],
    count: 3,
    gutter: 40,
  });
  const meanLine = trace(frame.plot, "rec-pencil", "rec-label--pencil");
  const gustLine = trace(frame.plot, "rec-ink", "rec-label--ink");
  const mark = svg("circle", { class: "rec-extreme", r: 3.5 }, frame.plot.layer);
  const markLabel = lettering(frame.plot.layer, "rec-label--ink");

  const head = (line, points) => {
    show(line.head, points.length > 0);
    if (points.length) set(line.head, { cx: points.at(-1)[0].toFixed(1), cy: points.at(-1)[1].toFixed(1) });
  };

  return {
    draw(state, { units }) {
      frame.layout(units);
      const { x, y } = frame.scales();
      const line = (points) => upTo(points, state.time).map(({ t, v }) => [x(t), y(v)]);

      const meanPoints = line(mean);
      const gustPoints = line(gust);
      set(meanLine.path, { d: pathOf(meanPoints) });
      set(gustLine.path, { d: pathOf(gustPoints) });
      head(meanLine, meanPoints);
      head(gustLine, gustPoints);

      // Each line is named where it ends, in the gutter.
      if (gustPoints.length) {
        gutterLabels(frame.plot, [
          { label: gustLine.label, text: "Gust", y: y(gust.at(-1).v) },
          { label: meanLine.label, text: "Mean", y: y(mean.at(-1).v) },
        ]);
      } else {
        gustLine.label.hide();
        meanLine.label.hide();
      }

      // Nothing of the record lies above its highest point.
      const reachedPeak = state.time >= strongest.t;
      show(mark, reachedPeak);
      if (reachedPeak) {
        const [mx, my] = [x(strongest.t), y(strongest.v)];
        set(mark, { cx: mx.toFixed(1), cy: my.toFixed(1) });
        markLabel.place(mx - 6, my - 6, [`Strongest gust, ${clock(strongest.t)}`]);
      } else {
        markLabel.hide();
      }
      frame.cursor(state.time);
    },
  };
}

// -- The Chikuma at Tategahana: six stated levels, never a smooth line ------
//
// The flash report states six levels, not a hydrograph: each is a dot, set
// down once the chart's time reaches it, and consecutive dots are joined by
// a dashed pencil line that says only "between these readings". The planned
// high-water level (from the figure's `data-planned`) is the red rule; the
// highest stated level is marked as the record.

function tategahanaRecord(node, window, data) {
  const points = parseSeries(data.tategahana_water_level.series).points.filter(
    ({ t }) => t >= window[0] && t <= window[1],
  );
  const planned = Number(node.closest("figure")?.dataset.planned);
  const record = extreme(points, "max");
  const frame = timeRecord(node, { window, step: 3, unit: "m", domain: [0, 15.5], count: 3 });
  const layer = frame.plot.layer;
  const rule = svg("path", { class: "rec-threshold" }, layer);
  const ruleLabel = lettering(layer, "rec-label--warning");
  const joins = svg("path", { class: "rec-join" }, layer);
  const joinLabel = lettering(layer, "rec-label--pencil");
  const dots = points.map(() => svg("circle", { class: "rec-reading", r: 2.5 }, layer));
  const mark = svg("circle", { class: "rec-extreme", r: 4 }, layer);
  const markLabel = lettering(layer, "rec-label--ink");

  return {
    draw(state, { units }) {
      frame.layout(units);
      const { x, y } = frame.scales();
      const plot = frame.plot;
      const shownPoints = reached(points, state.time).map(({ t, v }) => [x(t), y(v)]);

      // What the planned level's label keeps clear of, besides the line.
      const taken = [];
      const box = (x0, baseline, width) => ({ left: x0, right: x0 + width, top: baseline - 9, bottom: baseline + 3 });

      set(joins, { d: pathOf(shownPoints) });
      dots.forEach((dot, index) => {
        const point = shownPoints[index];
        show(dot, Boolean(point));
        if (point) set(dot, { cx: point[0].toFixed(1), cy: point[1].toFixed(1) });
      });

      // Under the first join, which rises to the right: clear of the dots.
      if (shownPoints.length >= 2) {
        const [[ax, ay], [bx, by]] = shownPoints;
        const [jx, jy] = [(ax + bx) / 2 + 6, (ay + by) / 2 + 12];
        joinLabel.place(jx, jy, ["Stated readings only"], "start");
        taken.push(box(jx, jy, joinLabel.width()));
      } else {
        joinLabel.hide();
      }

      const reachedRecord = state.time >= record.t;
      show(mark, reachedRecord);
      if (reachedRecord) {
        const [mx, my] = [x(record.t), y(record.v)];
        set(mark, { cx: mx.toFixed(1), cy: my.toFixed(1) });
        markLabel.place(mx + 4, my - 9, [`Record ${shown(record.v, "m", units)}, ${clock(record.t)}`]);
        const width = markLabel.width();
        taken.push(box(mx + 4 - width, my - 9, width), { left: mx - 9, right: mx + 9, top: my - 9, bottom: my + 9 });
      } else {
        markLabel.hide();
      }

      show(rule, Number.isFinite(planned));
      if (Number.isFinite(planned)) {
        const level = y(planned);
        set(rule, { d: `M${plot.left()} ${level.toFixed(1)}H${plot.right()}` });
        // The full name where it fits; on a narrow plot a shorter one, on
        // one line or two.
        const value = shown(planned, "m", units);
        const edges = { left: plot.left(), right: plot.right(), level };
        const names = [[`Planned high-water level, ${value}`], [`Planned high water, ${value}`], ["Planned high water,", value]];
        let at = null;
        for (const lines of names) {
          ruleLabel.place(plot.left() + 4, level - 4, lines, "start");
          at = ruleLabelPlace(edges, ruleLabel.width() + 4, shownPoints, taken, lines.length);
          if (at) break;
        }
        at ??= { x: plot.left() + 4, y: level - 4, anchor: "start" };
        set(ruleLabel.group, { transform: `translate(${at.x.toFixed(1)} ${at.y.toFixed(1)})` });
        ruleLabel.anchor(at.anchor);
      } else {
        ruleLabel.hide();
      }
      frame.cursor(state.time);
    },
  };
}

// -- The reconstructed lap: speed along the lap, with the car's place --------
//
// Drawn as far as the car has gone (`state.lap`, a fraction of the lap's
// time, from the scroll or the Play lap control), with a hairline at the
// car and the lap's clock in the figure's controls. Speeds read in mph or
// km/h, distances in miles or kilometres.

const kmh = (v) => v * 3.6;
const speed = (v, units) => display(figure(kmh(v).toFixed(0), "km/h"), units);

function lapRecord(node, _window, data) {
  const lap = parseLap(data.suzuka_lap_trace);
  const lengthKm = lap.length / 1000;
  const slowest = lap.samples.reduce((low, sample) => (sample.v < low.v ? sample : low));
  const clockNode = node.closest("figure")?.querySelector("[data-lap-clock]");
  const plot = createPlot(node, { margin: { left: 46 } });
  const line = trace(plot, "rec-ink", "rec-label--ink");
  const mark = svg("circle", { class: "rec-extreme", r: 3.5 }, plot.layer);
  const markLabel = lettering(plot.layer, "rec-label--ink");
  let x = null;
  let y = null;
  let rulesKey = "";

  const layout = (units) => {
    const resized = plot.measure();
    const key = `${plot.width}x${plot.height}|${units}`;
    if (!resized && key === rulesKey) return;
    rulesKey = key;
    const domain = [0, lap.top * 1.12];
    x = linear([0, lengthKm], [plot.left(), plot.right()]);
    y = linear(domain, [plot.bottom(), plot.top()]);
    const yTicks = axisTicks(domain, "m/s", units, { count: 3, metric: "km/h" }).map(({ value, label }) => ({ at: y(value), label }));
    const xTicks = axisTicks([0, lengthKm], "km", units, { count: 4 }).map(({ value, label }, i, all) => ({
      at: x(value),
      label: i === all.length - 1 ? `${label} ${units === "us" ? "mi" : "km"}` : label,
    }));
    plot.rule(yTicks, xTicks, { yUnit: units === "us" ? "mph" : "km/h" });
  };

  return {
    draw(state, { units }) {
      layout(units);
      const now = lapAt(lap, (state.lap ?? 0) * lap.duration);
      const points = lap.samples.slice(0, now.index + 1).map(({ s, v }) => [x(s / 1000), y(v)]);
      points.push([x(now.s / 1000), y(now.v)]);
      set(line.path, { d: pathOf(points) });

      const [hx, hy] = points.at(-1);
      show(line.head, true);
      set(line.head, { cx: hx.toFixed(1), cy: hy.toFixed(1) });
      // The speed now, beside the head: to its right while there is room.
      const speedNow = speed(now.v, units);
      const room = hx + 8 + speedNow.length * 5.8 < plot.right();
      line.label.place(room ? hx + 8 : hx - 8, Math.max(plot.top() + 9, hy - 6), [speedNow], room ? "start" : "end");

      const reachedSlowest = now.s >= slowest.s;
      show(mark, reachedSlowest);
      if (reachedSlowest) {
        const [mx, my] = [x(slowest.s / 1000), y(slowest.v)];
        set(mark, { cx: mx.toFixed(1), cy: my.toFixed(1) });
        markLabel.place(mx + 7, my + 4, [`Slowest, ${speed(slowest.v, units)}`], "start");
      } else {
        markLabel.hide();
      }
      plot.cursor(now.s > 0 && now.s < lap.length ? hx : null);

      // The page may render the clock afresh: compare with what it shows.
      const clock = lapClock(now.t);
      if (clockNode && clockNode.textContent !== clock) clockNode.textContent = clock;
    },
  };
}

const RECORDS = {
  lap: { draw: lapRecord, datasets: ["suzuka_lap_trace"] },
  tategahana: { draw: tategahanaRecord, datasets: ["tategahana_water_level"] },
  rain: { draw: rainRecord, datasets: ["yokkaichi_rain_10min", "hakone_rain_10min"] },
  pressure: { draw: pressureRecord, datasets: ["yokkaichi_pressure_sea_level"] },
  wind: { draw: windRecord, datasets: ["yokkaichi_wind_mean", "yokkaichi_wind_gust"] },
};

// The records of every stage in `root`, as one layer of the chart; `dataset`
// fetches a dataset by key. A record whose data does not come is left as
// its caption and text, which say what it shows.
export async function createRecords({ root, dataset }) {
  const stages = [...root.querySelectorAll("[data-stage]")];
  const wanted = new Set();
  const figures = [];

  for (const stage of stages) {
    const window = [Date.parse(stage.dataset.from), Date.parse(stage.dataset.to)];
    for (const node of stage.querySelectorAll("figure[data-record]")) {
      const record = RECORDS[node.dataset.record];
      if (!record) continue;
      record.datasets.forEach((key) => wanted.add(key));
      figures.push({ node, record, window });
    }
  }

  const keys = [...wanted];
  const results = await Promise.allSettled(keys.map((key) => dataset(key)));
  const data = Object.fromEntries(
    keys.flatMap((key, i) => (results[i].status === "fulfilled" ? [[key, results[i].value]] : [])),
  );

  const drawers = figures
    .filter(({ record }) => record.datasets.every((key) => data[key]))
    .map(({ node, record, window }) => {
      node.classList.add("is-drawn");
      return record.draw(node.querySelector(".record__plot"), window, data);
    });

  return {
    draw(state, env) {
      for (const drawer of drawers) drawer.draw(state, env);
    },
  };
}

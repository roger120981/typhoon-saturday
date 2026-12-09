// The timeline of chapter 6, ruled as a time axis down its margin: one
// year to so many pixels from the first event's January to the last
// event's December, the decades numbered, and each event marked at the
// precision its date is known to (a tick for a day, a bracket over a
// month or a year; dashed where the date is only "circa"), with a leader
// to its entry in the list. The list is the page's; the axis is drawn
// beside it once the page is ready, and again when the list reflows.

import { pathOf, pool, set, svg, text } from "../chart/svg.js";

const YEAR = 365.2425 * 86_400_000;
const DAY = 86_400_000;

// Time (ms) to y over `[top, bottom]`, from 1 January of `first` to
// 1 January of the year after `last`.
export function yearScale(first, last, [top, bottom]) {
  const from = Date.UTC(first, 0, 1);
  const to = Date.UTC(last + 1, 0, 1);
  return (t) => top + ((t - from) / (to - from)) * (bottom - top);
}

export function decades(first, last) {
  const out = [];
  for (let year = Math.ceil(first / 10) * 10; year <= last; year += 10) out.push(year);
  return out;
}

// An event's mark on the axis: a tick at its day, or a bracket over the
// month or year it is known to, from its first day to the end of its last.
export function markOf({ precision, from, to, circa = false }, y) {
  const start = Date.parse(from);
  const end = Date.parse(to) + DAY;
  return precision === "day"
    ? { kind: "tick", from: y(start), to: y(start), circa }
    : { kind: "bracket", from: y(start), to: y(end), circa };
}

const AXIS_X = 34;

function drawAxis(figure) {
  const svgNode = figure.querySelector(".timeline__axis");
  const list = figure.querySelector(".timeline__events");
  const rows = [...list.querySelectorAll(".event")];
  if (!svgNode || rows.length === 0) return;

  const first = Number(figure.dataset.first);
  const last = Number(figure.dataset.last);
  const box = svgNode.getBoundingClientRect();
  const width = box.width;
  const top = rows[0].querySelector(".event__date").getBoundingClientRect().top - box.top + 6;
  const lastDate = rows.at(-1).querySelector(".event__date").getBoundingClientRect();
  const bottom = lastDate.bottom - box.top;
  const y = yearScale(first, last, [top, bottom]);

  set(svgNode, { viewBox: `0 0 ${width.toFixed(1)} ${box.height.toFixed(1)}` });
  const parts = svgNode.__timeline ?? (svgNode.__timeline = {
    axis: svg("path", { class: "timeline__rule" }, svgNode),
    ticks: pool(svgNode, (parent) => svg("path", { class: "timeline__tick" }, parent)),
    years: pool(svgNode, (parent) => svg("text", { class: "timeline__year", "text-anchor": "end" }, parent)),
    marks: pool(svgNode, (parent) => svg("path", { class: "timeline__mark" }, parent)),
    leaders: pool(svgNode, (parent) => svg("path", { class: "timeline__leader" }, parent)),
  });

  set(parts.axis, { d: pathOf([[AXIS_X, y(Date.UTC(first, 0, 1))], [AXIS_X, y(Date.UTC(last + 1, 0, 1))]]) });

  const numbered = [first, ...decades(first, last).filter((year) => year - first >= 2), last];
  parts.ticks(numbered.length).forEach((tick, i) => {
    const at = y(Date.UTC(numbered[i], 0, 1));
    set(tick, { d: pathOf([[AXIS_X - 4, at], [AXIS_X, at]]) });
  });
  parts.years(numbered.length).forEach((label, i) => {
    set(label, { x: AXIS_X - 6, y: (y(Date.UTC(numbered[i], 0, 1)) + 3.5).toFixed(1) });
    text(label, String(numbered[i]));
  });

  // Each event: its mark right of the axis, and a leader from the mark to
  // the top of its entry, at the svg's right edge.
  const marks = parts.marks(rows.length);
  const leaders = parts.leaders(rows.length);
  rows.forEach((row, i) => {
    const mark = markOf(
      { precision: row.dataset.precision, from: row.dataset.from, to: row.dataset.to, circa: row.classList.contains("event--circa") },
      y,
    );
    const middle = (mark.from + mark.to) / 2;
    const d =
      mark.kind === "tick"
        ? pathOf([[AXIS_X, mark.from], [AXIS_X + 7, mark.from]])
        : pathOf([[AXIS_X + 3, mark.from], [AXIS_X + 7, mark.from], [AXIS_X + 7, Math.max(mark.to, mark.from + 2)], [AXIS_X + 3, Math.max(mark.to, mark.from + 2)]]);
    set(marks[i], { d, class: mark.circa ? "timeline__mark timeline__mark--circa" : "timeline__mark" });

    const date = row.querySelector(".event__date").getBoundingClientRect();
    const rowY = date.top + date.height / 2 - box.top;
    set(leaders[i], { d: pathOf([[AXIS_X + 9, middle], [width - 10, rowY], [width - 2, rowY]]) });
  });
}

export function createTimeline(root) {
  const figures = [...root.querySelectorAll("[data-timeline]")];
  const draw = () => figures.forEach(drawAxis);
  draw();
  const observer = new ResizeObserver(draw);
  figures.forEach((figure) => observer.observe(figure));
  return { draw };
}

// A record's plot on its SVG: its size, measured on resize, its scales and
// the ruling every record shares (pencil gridlines, an ink baseline, tick
// labels in the reader's units). The record draws its own lines on top.

import { svg, set, text, show, pool } from "../chart/svg.js";

// Room for the tick labels: values on the left, times along the foot.
const MARGIN = { top: 14, right: 6, bottom: 20, left: 38 };

export function linear([d0, d1], [r0, r1]) {
  const span = d1 - d0 || 1;
  return (value) => r0 + ((value - d0) / span) * (r1 - r0);
}

export function createPlot(node, { margin = {} } = {}) {
  const inset = { ...MARGIN, ...margin };
  const grid = svg("g", { class: "rec-grid" }, node);
  const axis = svg("g", { class: "rec-axis" }, node);
  const base = svg("path", { class: "rec-base" }, axis);
  const yLabels = pool(axis, (parent) => svg("text", { class: "rec-tick", "text-anchor": "end" }, parent));
  const xLabels = pool(axis, (parent) => svg("text", { class: "rec-tick", "text-anchor": "middle" }, parent));
  const yLines = pool(grid, (parent) => svg("path", { class: "rec-gridline" }, parent));
  const xLines = pool(grid, (parent) => svg("path", { class: "rec-gridline" }, parent));
  const layer = svg("g", { class: "rec-marks" }, node);
  const cursor = svg("path", { class: "rec-cursor" }, node);

  let size = { width: 0, height: 0 };

  const plot = {
    layer,
    inset,
    get width() {
      return size.width;
    },
    get height() {
      return size.height;
    },
    left: () => inset.left,
    right: () => size.width - inset.right,
    top: () => inset.top,
    bottom: () => size.height - inset.bottom,

    // The plot's size in CSS pixels; true when it changed.
    measure() {
      const box = node.getBoundingClientRect();
      const next = { width: Math.round(box.width), height: Math.round(box.height) };
      if (next.width === size.width && next.height === size.height) return false;
      size = next;
      set(node, { viewBox: `0 0 ${size.width} ${size.height}` });
      return true;
    },

    // Rules the plot: `yTicks` and `xTicks` as `{at, label}` in pixels.
    rule(yTicks, xTicks, { yUnit = "" } = {}) {
      const [left, right, bottom] = [plot.left(), plot.right(), plot.bottom()];
      set(base, { d: `M${left} ${bottom}H${right}` });

      yLines(yTicks.length).forEach((line, i) => set(line, { d: `M${left} ${yTicks[i].at.toFixed(1)}H${right}` }));
      yLabels(yTicks.length).forEach((label, i) => {
        set(label, { x: left - 5, y: (yTicks[i].at + 3.5).toFixed(1) });
        text(label, i === yTicks.length - 1 && yUnit ? `${yTicks[i].label} ${yUnit}` : yTicks[i].label);
      });

      xLines(xTicks.length).forEach((line, i) =>
        set(line, { d: `M${xTicks[i].at.toFixed(1)} ${plot.top()}V${bottom + 3}` }),
      );
      xLabels(xTicks.length).forEach((label, i) => {
        const at = xTicks[i].at;
        const anchor = at <= left + 4 ? "start" : at >= right - 4 ? "end" : "middle";
        set(label, { x: at.toFixed(1), y: bottom + 14, "text-anchor": anchor });
        text(label, xTicks[i].label);
      });
    },

    // A hairline at the chart's time, or none.
    cursor(x) {
      show(cursor, x !== null);
      if (x !== null) set(cursor, { d: `M${x.toFixed(1)} ${plot.top() - 4}V${plot.bottom()}` });
    },
  };

  return plot;
}

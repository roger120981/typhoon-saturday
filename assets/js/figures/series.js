// The instrument records' arithmetic: a time series as the CMS stores it,
// accumulated, searched for its extremes and revealed up to the chart's
// time, and an axis ruled at round values of the reader's unit. Pure.

import { convert, usUnit } from "../units.js";

// A time-series value (`{unit, points: [[iso, value], ...]}`) as `{unit,
// points: [{t, v}]}` in time order, without its gaps.
export function parseSeries(series) {
  const points = (series?.points ?? [])
    .map(([time, value]) => ({ t: Date.parse(time), v: value }))
    .filter(({ t, v }) => Number.isFinite(t) && typeof v === "number")
    .sort((a, b) => a.t - b.t);

  return { unit: series?.unit ?? null, points };
}

// Totals stamped at the end of each interval, accumulated from zero at
// `from` through every interval that ends by `to`.
export function cumulative(points, from, to) {
  const out = [{ t: from, v: 0 }];
  let total = 0;

  for (const { t, v } of points) {
    if (t <= from || t > to) continue;
    total = Math.round((total + v) * 1000) / 1000;
    out.push({ t, v: total });
  }
  return out;
}

// The first lowest ("min") or highest ("max") point.
export function extreme(points, kind) {
  let found = null;
  for (const point of points) {
    if (!found || (kind === "min" ? point.v < found.v : point.v > found.v)) found = point;
  }
  return found;
}

// A continuous record as far as `time`: every reading so far and, between
// two readings, a point on the line joining them.
export function upTo(points, time) {
  const shown = [];

  for (let i = 0; i < points.length; i++) {
    const point = points[i];
    if (point.t <= time) {
      shown.push(point);
      continue;
    }
    const previous = points[i - 1];
    if (previous) {
      const share = (time - previous.t) / (point.t - previous.t);
      shown.push({ t: time, v: previous.v + (point.v - previous.v) * share });
    }
    break;
  }
  return shown;
}

// Sparse readings shown only once each is reached: nothing is drawn between
// them that was not stated.
export function reached(points, time) {
  return points.filter(({ t }) => t <= time);
}

// The unit an axis reads in: US customary, or the measured unit for metric
// readers unless `metric` names another (km/h for a modelled speed).
export function displayUnit(unit, system, { metric } = {}) {
  return system === "us" ? usUnit(unit) : (metric ?? unit);
}

function niceStep(raw) {
  const power = 10 ** Math.floor(Math.log10(raw));
  const fraction = raw / power;
  return power * (fraction <= 1 ? 1 : fraction <= 2 ? 2 : fraction <= 5 ? 5 : 10);
}

// About `count` ticks at round values of the reader's unit within `domain`
// (in the data's `unit`), each with its `value` in the data's unit, to be
// placed, and its `label` in the reader's.
export function axisTicks([min, max], unit, system, { count = 5, metric } = {}) {
  const shown = displayUnit(unit, system, { metric });
  const low = convert(min, unit, shown);
  const high = convert(max, unit, shown);
  const step = niceStep((high - low) / count);
  const decimals = Math.max(0, -Math.floor(Math.log10(step) + 1e-9));
  const ticks = [];

  for (let k = Math.ceil(low / step - 1e-9); k * step <= high + 1e-9; k++) {
    const value = Number((k * step).toFixed(decimals));
    ticks.push({ value: convert(value, shown, unit), label: value.toFixed(decimals) });
  }
  return ticks;
}

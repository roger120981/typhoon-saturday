// Converts and formats measured figures for a reader of US customary units or
// metric ones: the browser's half of TyphoonSaturday.Units, for the chart's
// labels and readouts. Pure; both halves run test/fixtures/units/figures.json.
//
// A converted figure keeps the precision of its source: it is rounded to the
// place nearest the size of the source's last written digit ("10" km reads as
// 6 mi, "190" km as 118 mi), with at least one and at most three significant
// figures, within the decimals each unit is usually given to; pressure in inHg
// always has two decimals. Number and unit are joined by a no-break space.

const NBSP = " ";

// Each unit's size in its dimension's base unit (m, m/s, Pa).
const UNITS = {
  mm: ["length", 0.001],
  m: ["length", 1],
  km: ["length", 1000],
  in: ["length", 0.0254],
  ft: ["length", 0.3048],
  mi: ["length", 1609.344],
  nmi: ["length", 1852],
  "m/s": ["speed", 1],
  "km/h": ["speed", 1000 / 3600],
  mph: ["speed", 0.44704],
  kt: ["speed", 1852 / 3600],
  hPa: ["pressure", 100],
  inHg: ["pressure", 3386.389],
};

// The US customary unit a measured unit is read in, and for knots, which
// belong to neither system, the metric one as well.
const US = { mm: "in", m: "ft", km: "mi", "km/h": "mph", "m/s": "mph", hPa: "inHg", kt: "mph" };
const METRIC = { kt: "km/h" };

// The most decimals a converted value shows, or a fixed number of decimals.
const DECIMALS = {
  in: 2,
  ft: 1,
  mi: 1,
  mph: 0,
  "km/h": 0,
  inHg: { fixed: 2 },
};
const MAX_SIGNIFICANT = 3;

export const SYSTEMS = ["us", "metric"];

// The US customary unit a measured unit is read in.
export function usUnit(name) {
  const found = US[name];
  if (!found) throw new Error(`unknown unit ${JSON.stringify(name)}`);
  return found;
}

function unit(name) {
  const found = UNITS[name];
  if (!found) throw new Error(`unknown unit ${JSON.stringify(name)}`);
  return found;
}

export function convert(value, from, to) {
  const [dimension, fromSize] = unit(from);
  const [toDimension, toSize] = unit(to);
  if (dimension !== toDimension) throw new Error(`cannot convert ${from} to ${to}`);
  return (value * fromSize) / toSize;
}

// The decimal places of a number as written: "190" has none, "0.50" two.
export function decimalPlaces(text) {
  const [, fraction = ""] = String(text).split(".", 2);
  return fraction.replace(/[^0-9]/g, "").length;
}

function scaled(value, decimals) {
  return decimals >= 0 ? Math.round(value * 10 ** decimals) : Math.round(value / 10 ** -decimals);
}

// The decimals that keep `significant` figures, negative to round to tens and
// beyond; a value rounding up into the next power of ten loses one more.
function decimalsFor(value, significant) {
  if (value === 0) return 0;
  const decimals = significant - 1 - Math.floor(Math.log10(Math.abs(value)));
  return Math.abs(scaled(value, decimals)) >= 10 ** significant ? decimals - 1 : decimals;
}

function group(digits) {
  return digits.replace(/\B(?=(\d{3})+(?!\d))/g, ",");
}

function formatDecimals(value, decimals) {
  if (decimals <= 0) return group(String(scaled(value, decimals) * 10 ** -decimals));

  const scaledValue = scaled(value, decimals);
  const size = 10 ** decimals;
  const fraction = String(scaledValue % size).padStart(decimals, "0");
  return `${group(String(Math.trunc(scaledValue / size)))}.${fraction}`;
}

// Formats `value`, already in `unitName`, to the place nearest `resolution`,
// the size of the source's last written digit in that unit, with at least one
// and at most three significant figures, within the unit's decimals, and with
// thousands separators.
export function format(value, resolution, unitName) {
  const rounding = DECIMALS[unitName] ?? 1;
  if (rounding.fixed !== undefined) return formatDecimals(value, rounding.fixed);

  const nearest = -Math.round(Math.log10(resolution));
  const decimals = Math.min(
    Math.max(nearest, decimalsFor(value, 1)),
    decimalsFor(value, MAX_SIGNIFICANT),
    rounding,
  );
  return formatDecimals(value, decimals);
}

function converted(value, places, from, to) {
  const resolution = convert(10 ** -places, from, to);
  return `${format(convert(value, from, to), resolution, to)}${NBSP}${to}`;
}

function parse(text) {
  const number = Number(text.replace(/,/g, ""));
  if (text === "" || !Number.isFinite(number)) throw new Error(`not a number: ${text}`);
  return number;
}

// A figure as written (`"922.5"`, or a number from a dataset) in `unitName`:
// its value, its original, its US customary equivalent and, for knots, its
// metric one.
export function figure(written, unitName) {
  const usUnit = US[unitName];
  if (!usUnit) throw new Error(`unknown unit ${JSON.stringify(unitName)}`);

  const text = String(written).trim();
  const value = parse(text);
  const places = decimalPlaces(text);
  const metricUnit = METRIC[unitName];

  return {
    value,
    unit: unitName,
    original: `${text}${NBSP}${unitName}`,
    us: converted(value, places, unitName, usUnit),
    metric: metricUnit ? converted(value, places, unitName, metricUnit) : null,
  };
}

// The figure as a reader of "us" or "metric" units reads it; the measured
// original is always there.
export function display(fig, system) {
  if (fig.metric === null) return system === "us" ? `${fig.us} (${fig.original})` : fig.original;
  return `${fig.original} (${system === "us" ? fig.us : fig.metric})`;
}

// Only the reader's equivalent, for tight chart labels that show the original
// next to it: "184 mph" or "296 km/h" for knots, the original for metric.
export function equivalent(fig, system) {
  if (fig.metric === null) return system === "us" ? fig.us : fig.original;
  return system === "us" ? fig.us : fig.metric;
}

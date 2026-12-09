// The chart's graticule: lines of longitude and latitude at a step that
// suits the scale, and their degree labels in the margin. Pure.

const MINUTE = 1 / 60;

// [below this zoom, step, major step], degrees. The ocean-wide chart has 5°
// lines with every 10° heavier; closer in the steps go down to minutes.
const STEPS = [
  [2.5, 10, 30],
  [5.6, 5, 10],
  [6.6, 2, 10],
  [7.6, 1, 5],
  [8.6, 0.5, 1],
  [9.6, 0.25, 1],
  [10.6, 10 * MINUTE, 1],
  [11.6, 5 * MINUTE, 0.5],
  [12.6, 2 * MINUTE, 10 * MINUTE],
  [13.6, MINUTE, 5 * MINUTE],
  [Infinity, MINUTE / 2, 5 * MINUTE],
];

export function stepFor(zoom) {
  const [, step, major] = STEPS.find(([below]) => zoom < below);
  return { step, major };
}

const clean = (value) => Math.round(value * 1e9) / 1e9;
const isMultiple = (value, of) => Math.abs(value / of - Math.round(value / of)) < 1e-6;

// Lines covering `[[west, south], [east, north]]`, as GeoJSON. Each line is
// straight on the chart (Web Mercator), so two points make it.
export function graticule([[west, south], [east, north]], { step, major }) {
  const features = [];
  const from = (min) => Math.floor(min / step) * step;
  const to = (max) => Math.ceil(max / step) * step;
  const latFrom = Math.max(-85, from(south));
  const latTo = Math.min(85, to(north));

  for (let k = 0; from(west) + k * step <= to(east) + 1e-9; k++) {
    const value = clean(from(west) + k * step);
    features.push(line("lng", value, isMultiple(value, major), [[value, latFrom], [value, latTo]]));
  }

  for (let k = 0; latFrom + k * step <= latTo + 1e-9; k++) {
    const value = clean(latFrom + k * step);
    features.push(line("lat", value, isMultiple(value, major), [[from(west), value], [to(east), value]]));
  }

  return { type: "FeatureCollection", features };
}

function line(axis, value, major, coordinates) {
  return {
    type: "Feature",
    properties: { axis, value, major },
    geometry: { type: "LineString", coordinates },
  };
}

// "140°E", "34°50′N", "136°32′30″E".
export function formatDegree(value, axis) {
  const wrapped = axis === "lng" ? ((((value + 180) % 360) + 360) % 360) - 180 : value;
  const seconds = Math.round(Math.abs(wrapped) * 3600);
  const degrees = Math.floor(seconds / 3600);
  const minutes = Math.floor((seconds % 3600) / 60);
  const rest = seconds % 60;

  let text = `${degrees}°`;
  if (minutes || rest) text += `${minutes}′`;
  if (rest) text += `${rest}″`;

  if (seconds === 0 || (axis === "lng" && seconds === 180 * 3600)) return text;
  if (axis === "lng") return text + (wrapped > 0 ? "E" : "W");
  return text + (wrapped > 0 ? "N" : "S");
}

// Where the straight line through screen points `a` and `b` crosses the edges
// of `frame` ({left, top, right, bottom}): top and bottom first, then left
// and right, a corner once.
export function edgeCrossings([ax, ay], [bx, by], frame) {
  const { left, top, right, bottom } = frame;
  const dx = bx - ax;
  const dy = by - ay;
  const found = [];

  const add = (edge, x, y) => {
    if (found.some((p) => Math.abs(p.x - x) < 0.5 && Math.abs(p.y - y) < 0.5)) return;
    found.push({ edge, x, y });
  };

  if (dy !== 0) {
    for (const [edge, y] of [["top", top], ["bottom", bottom]]) {
      const x = ax + ((y - ay) * dx) / dy;
      if (x >= left && x <= right) add(edge, x, y);
    }
  }

  if (dx !== 0) {
    for (const [edge, x] of [["left", left], ["right", right]]) {
      const y = ay + ((x - ax) * dy) / dx;
      if (y >= top && y <= bottom) add(edge, x, y);
    }
  }

  return found;
}

// The positions along an edge kept for labels, in order: each at least
// `spacing` pixels from every one kept before it.
export function spaced(positions, spacing) {
  const kept = [];
  for (const position of positions) {
    if (kept.every((other) => Math.abs(other - position) >= spacing)) kept.push(position);
  }
  return kept;
}

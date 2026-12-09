// Where a label goes on the chart: the first of its candidate places that
// the frame does not cut, no other label holds and no line drawn on the
// chart (a track, say) runs through. Pure.
//
// A place is `{dx, dy, anchor}` from the labelled point: `dy` to the text's
// (first) baseline, `anchor` "start", "middle" or "end" as in SVG. A label of several
// lines sets each a `LINE` below the last. A box is in pixels on the sheet.

const MARGIN = 4;
const ASCENT = 10;
const DESCENT = 3;
export const LINE = 13;

function boxOf([x, y], { dx, dy, anchor }, width, lines = 1) {
  const left = anchor === "end" ? x + dx - width : anchor === "middle" ? x + dx - width / 2 : x + dx;
  return { left, right: left + width, top: y + dy - ASCENT, bottom: y + dy + DESCENT + (lines - 1) * LINE };
}

const inside = (box, frame) =>
  box.left >= MARGIN && box.right <= frame.width - MARGIN && box.top >= MARGIN && box.bottom <= frame.height - MARGIN;
const overlaps = (a, b) => a.left < b.right && b.left < a.right && a.top < b.bottom && b.top < a.bottom;

// Whether a polyline ([[x, y], ...]) runs through a box: each segment is
// clipped to the box (Liang-Barsky).
export function crosses(box, points) {
  for (let i = 1; i < points.length; i++) {
    const [x0, y0] = points[i - 1];
    const [x1, y1] = points[i];
    const dx = x1 - x0;
    const dy = y1 - y0;
    let enter = 0;
    let leave = 1;
    const edges = [
      [-dx, x0 - box.left],
      [dx, box.right - x0],
      [-dy, y0 - box.top],
      [dy, box.bottom - y0],
    ];
    const hit = edges.every(([p, q]) => {
      if (p === 0) return q >= 0;
      const r = q / p;
      if (p < 0) enter = Math.max(enter, r);
      else leave = Math.min(leave, r);
      return enter <= leave;
    });
    if (hit) return true;
  }
  return false;
}

// Whether a label's box is clear: inside the frame, apart from the boxes
// other labels hold and off the lines drawn.
export function isClear(box, frame, taken = [], paths = []) {
  return inside(box, frame) && !taken.some((other) => overlaps(other, box)) && !paths.some((path) => crosses(box, path));
}

// Whether a point lies on the sheet, inside the frame. A label whose point
// is off it is not drawn rather than slid in from beyond the edge.
export function onSheet([x, y], frame) {
  return x >= 0 && x <= frame.width && y >= 0 && y <= frame.height;
}

function slid(place, box, frame) {
  let shift = 0;
  if (box.left < MARGIN) shift = MARGIN - box.left;
  else if (box.right > frame.width - MARGIN) shift = frame.width - MARGIN - box.right;

  return { ...place, dx: place.dx + shift, box: { ...box, left: box.left + shift, right: box.right + shift } };
}

export function placeLabel(point, width, places, frame, taken = [], paths = [], lines = 1) {
  for (const place of places) {
    const box = boxOf(point, place, width, lines);
    if (isClear(box, frame, taken, paths)) return { ...place, box };
  }

  // No clear place inside the frame: the first that is clear once slid
  // inside it, else the first apart from other labels, else the first.
  const fitted = places.map((place) => slid(place, boxOf(point, place, width, lines), frame));
  return (
    fitted.find((place) => isClear(place.box, frame, taken, paths)) ??
    fitted.find((place) => isClear(place.box, frame, taken)) ??
    fitted[0]
  );
}

// The leader from a labelled point to its placed label, relative to the
// point: to the label's near end beside it, or straight down when the label
// lies under the point.
export function leaderTo([x, y], { box }) {
  const left = box.left - x;
  const right = box.right - x;

  if (left > 0) return { from: [3, 4], to: [left - 3, box.bottom - y - 7] };
  if (right < 0) return { from: [-3, 4], to: [right + 3, box.bottom - y - 7] };
  return { from: [0, 5], to: [0, box.top - y - 2] };
}

// Where to letter a closed ring on its own line, as an isobar is lettered:
// a point of the ring whose label box, centred on it, is inside the frame,
// apart from the `taken` boxes and off the other `paths`. The preferred
// `rays` (indices into the ring's points) come first, then every other
// point from the frame's middle outwards, so a ring that runs out of the
// frame is lettered on the arc that stays in it. Null where none is clear.
const RING_LABEL_HEIGHT = 14;

export function ringLabelSpot(points, width, frame, { rays = [], taken = [], paths = [] } = {}) {
  const count = points.length > 1 && points.at(-1) === points[0] ? points.length - 1 : points.length;
  const middle = [frame.width / 2, frame.height / 2];
  const rest = [...Array(count).keys()]
    .filter((index) => !rays.includes(index))
    .sort((a, b) => Math.hypot(points[a][0] - middle[0], points[a][1] - middle[1]) - Math.hypot(points[b][0] - middle[0], points[b][1] - middle[1]));

  for (const index of [...rays.filter((ray) => ray < count), ...rest]) {
    const [x, y] = points[index];
    const box = {
      left: x - width / 2 - 3,
      right: x + width / 2 + 3,
      top: y - RING_LABEL_HEIGHT / 2,
      bottom: y + RING_LABEL_HEIGHT / 2,
    };
    if (isClear(box, frame, taken, paths)) return { index, x, y, box };
  }

  return null;
}

// Where a printed note of `size` ({width, height}) goes beside the lettered
// box it explains (`anchor`): under it, else over it, each from the label's
// left end, then its right; else in a corner of the band the camera fits
// (`band`, the frame's insets), the top right first. The note stays inside
// the band, apart from the `taken` boxes and off the `paths`. Null where
// none is clear.
const NOTE_GAP = 6;

export function noteSpot(anchor, { width, height }, frame, band, taken = [], paths = []) {
  const limit = { left: band.left, right: frame.width - band.right, top: band.top, bottom: frame.height - band.bottom };
  const at = (left, top) => ({ left, top, right: left + width, bottom: top + height });

  const beside = anchor
    ? [
        at(anchor.left, anchor.bottom + NOTE_GAP),
        at(anchor.right - width, anchor.bottom + NOTE_GAP),
        at(anchor.left, anchor.top - NOTE_GAP - height),
        at(anchor.right - width, anchor.top - NOTE_GAP - height),
      ]
    : [];
  const corners = [
    at(limit.right - width, limit.top),
    at(limit.right - width, limit.bottom - height),
    at(limit.left, limit.top),
    at(limit.left, limit.bottom - height),
  ];

  const within = (box) => box.left >= limit.left && box.right <= limit.right && box.top >= limit.top && box.bottom <= limit.bottom;
  return [...beside, ...corners].find((box) => within(box) && isClear(box, frame, taken, paths)) ?? null;
}

// Where a label goes on the chart: the first of its candidate places that
// the frame does not cut, no other label holds and no line drawn on the
// chart (a track, say) runs through. Pure.
//
// A place is `{dx, dy, anchor}` from the labelled point: `dy` to the text's
// baseline, `anchor` "start" or "end" as in SVG. A box is in pixels on the
// sheet.

const MARGIN = 4;
const ASCENT = 10;
const DESCENT = 3;

function boxOf([x, y], { dx, dy, anchor }, width) {
  const left = anchor === "end" ? x + dx - width : x + dx;
  return { left, right: left + width, top: y + dy - ASCENT, bottom: y + dy + DESCENT };
}

// The attribution runs along the frame's foot.
const FOOT = 24;

const inside = (box, frame) =>
  box.left >= MARGIN && box.right <= frame.width - MARGIN && box.top >= MARGIN && box.bottom <= frame.height - FOOT;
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

function slid(place, box, frame) {
  let shift = 0;
  if (box.left < MARGIN) shift = MARGIN - box.left;
  else if (box.right > frame.width - MARGIN) shift = frame.width - MARGIN - box.right;

  return { ...place, dx: place.dx + shift, box: { ...box, left: box.left + shift, right: box.right + shift } };
}

export function placeLabel(point, width, places, frame, taken = [], paths = []) {
  for (const place of places) {
    const box = boxOf(point, place, width);
    if (isClear(box, frame, taken, paths)) return { ...place, box };
  }

  // No clear place inside the frame: the first that is clear once slid
  // inside it, else the first apart from other labels, else the first.
  const fitted = places.map((place) => slid(place, boxOf(point, place, width), frame));
  return (
    fitted.find((place) => isClear(place.box, frame, taken, paths)) ??
    fitted.find((place) => isClear(place.box, frame, taken)) ??
    fitted[0]
  );
}

// A column of labels (a list of widths), stacked a step apart and centred
// on `y`, starting at `x` or further left so that the widest fits inside the
// frame. Moved up or down a step at a time until every label is clear; null
// where none of those places is. Each box's `y` is its label's middle.
const SHIFTS = [0, -1, 1, -2, 2, -3, 3, -4, 4, -5, 5, -6, 6];

export function placeColumn([x, y], widths, step, frame, taken = [], paths = []) {
  const left = Math.min(x, frame.width - MARGIN - Math.max(...widths));
  const middle = (widths.length - 1) / 2;

  for (const shift of SHIFTS) {
    const boxes = widths.map((width, i) => {
      const cy = y + (i - middle + shift) * step;
      return { left, right: left + width, top: cy - 7, bottom: cy + 7, y: cy };
    });
    if (boxes.every((box) => isClear(box, frame, taken, paths))) return { x: left, boxes };
  }

  return null;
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

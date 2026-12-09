// The graticule on the map, at a step that suits the zoom, and its degree
// labels in the chart's margin: longitudes along the top edge, latitudes up
// the right edge, each with a tick across the neatline. The lines are a
// GeoJSON source of the map's style, given new data only when the step
// changes or the view leaves the area they cover.

import { edgeCrossings, formatDegree, graticule, spaced, stepFor } from "./graticule.js";

const SOURCE = "graticule";
// Labels closer together than this, in pixels, are thinned to the major lines.
const MIN_LABEL_SPACING = 72;
const CORNER = 28;

function within([[w, s], [e, n]], [[cw, cs], [ce, cn]]) {
  return w >= cw && s >= cs && e <= ce && n <= cn;
}

function padded([[w, s], [e, n]]) {
  const dx = (e - w) * 0.5;
  const dy = (n - s) * 0.5;
  return [
    [w - dx, Math.max(-85, s - dy)],
    [e + dx, Math.min(85, n + dy)],
  ];
}

const isMultiple = (value, of) => Math.abs(value / of - Math.round(value / of)) < 1e-6;

export function createGraticule({ map, margin }) {
  let step = null;
  let covered = null;
  let lines = [];
  const labels = [];
  const transforms = new WeakMap();

  function label(index) {
    if (!labels[index]) {
      const node = document.createElement("span");
      margin.appendChild(node);
      labels[index] = node;
    }
    return labels[index];
  }

  function place(node, axis, value, transform) {
    const text = formatDegree(value, axis);
    if (node.textContent !== text) node.textContent = text;
    const className = axis === "lng" ? "degree degree--top" : "degree degree--right";
    if (node.className !== className) node.className = className;
    if (transforms.get(node) !== transform) {
      transforms.set(node, transform);
      node.style.transform = transform;
    }
    node.hidden = false;
  }

  return {
    // `frame` is the map's size and `offset` its top-left corner in the
    // viewport.
    update({ frame, offset }) {
      const source = map.getSource(SOURCE);
      if (!source) return;

      const zoom = map.getZoom();
      const grid = stepFor(zoom);
      const bounds = map.getBounds();
      const view = [
        [bounds.getWest(), bounds.getSouth()],
        [bounds.getEast(), bounds.getNorth()],
      ];

      if (grid.step !== step || !covered || !within(view, covered)) {
        step = grid.step;
        covered = padded(view);
        const data = graticule(covered, grid);
        lines = data.features.map((feature) => feature.properties);
        source.setData(data);
      }

      const center = map.getCenter();
      const [x0] = toXY(map.project([center.lng, center.lat]));
      const [x1] = toXY(map.project([center.lng + grid.step, center.lat]));
      const every = Math.abs(x1 - x0) >= MIN_LABEL_SPACING ? grid.step : grid.major;
      const halfSpan = (view[1][1] - view[0][1]) / 4;
      const box = { left: 0, top: 0, right: frame.width, bottom: frame.height };

      // A tilted or turned chart can crowd an edge's crossings: each label
      // keeps its distance from those placed before it on the same edge.
      const placed = { lng: [], lat: [] };
      let used = 0;
      for (const { axis, value } of lines) {
        if (!isMultiple(value, every)) continue;

        const [a, b] =
          axis === "lng"
            ? [[value, center.lat - halfSpan], [value, center.lat + halfSpan]]
            : [[center.lng - 1, value], [center.lng + 1, value]];
        const hits = edgeCrossings(toXY(map.project(a)), toXY(map.project(b)), box);
        const hit = hits.find((each) => each.edge === (axis === "lng" ? "top" : "right"));
        if (!hit) continue;

        const along = axis === "lng" ? hit.x : hit.y;
        const length = axis === "lng" ? frame.width : frame.height;
        if (along < CORNER || along > length - CORNER) continue;
        if (spaced([...placed[axis], along], MIN_LABEL_SPACING).length <= placed[axis].length) continue;
        placed[axis].push(along);

        const transform =
          axis === "lng"
            ? `translate(${(offset.left + hit.x).toFixed(1)}px, ${offset.top.toFixed(1)}px) translate(-50%, -100%)`
            : `translate(${(offset.left + frame.width).toFixed(1)}px, ${(offset.top + hit.y).toFixed(1)}px) translateY(-50%)`;
        place(label(used), axis, value, transform);
        used += 1;
      }

      for (let i = used; i < labels.length; i++) labels[i].hidden = true;
    },
  };
}

function toXY(point) {
  return [point.x, point.y];
}

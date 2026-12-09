// Small helpers for drawing on the chart's SVG sheet. Each frame sets only
// the attributes whose value changed, and reads nothing back from the DOM.

const NS = "http://www.w3.org/2000/svg";
const written = new WeakMap();

export function svg(name, attributes = {}, parent = null) {
  const node = document.createElementNS(NS, name);
  for (const [key, value] of Object.entries(attributes)) node.setAttribute(key, value);
  if (parent) parent.appendChild(node);
  return node;
}

// Sets `attributes` on `node`, skipping those already at that value.
export function set(node, attributes) {
  let cache = written.get(node);
  if (!cache) written.set(node, (cache = {}));

  for (const [key, value] of Object.entries(attributes)) {
    const text = String(value);
    if (cache[key] !== text) {
      cache[key] = text;
      node.setAttribute(key, text);
    }
  }
}

export function text(node, value) {
  if (node.textContent !== value) node.textContent = value;
}

export function show(node, visible) {
  set(node, { visibility: visible ? "visible" : "hidden" });
}

// "M1.0 2.0L3.0 4.0…" through screen points `[x, y]`.
export function pathOf(points) {
  let d = "";
  for (let i = 0; i < points.length; i++) {
    const [x, y] = points[i];
    d += `${i === 0 ? "M" : "L"}${x.toFixed(1)} ${y.toFixed(1)}`;
  }
  return d;
}

// A pool of like nodes: `take(n)` returns n of them, created as needed, and
// hides the rest.
export function pool(parent, create) {
  const nodes = [];

  return function take(count) {
    while (nodes.length < count) nodes.push(create(parent));
    nodes.forEach((node, index) => show(node, index < count));
    return nodes.slice(0, count);
  };
}

// Draws `node` (with `pathLength="1"`) on as a pen would, unless the reader
// prefers reduced motion.
export function drawOn(node, reducedMotion, duration = 650) {
  if (reducedMotion || typeof node.animate !== "function") return;
  node.animate([{ strokeDashoffset: 1 }, { strokeDashoffset: 0 }], {
    duration,
    easing: "cubic-bezier(0.16, 1, 0.3, 1)",
  });
}

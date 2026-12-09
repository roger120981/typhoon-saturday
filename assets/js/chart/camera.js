// Turns a chapter's camera, as the CMS stores it, into a MapLibre camera
// call, and fits it to the screen the chart has. Pure.

// Cameras are written for this much chart, in CSS pixels: a desktop screen
// less the text column. A smaller chart zooms out to keep the same view, a
// larger one zooms in a little.
const REFERENCE = { width: 1000, height: 760 };
const ZOOM_RANGE = [-3, 0.5];

function position(camera) {
  return {
    center: camera.center,
    zoom: camera.zoom,
    pitch: camera.pitch ?? 0,
    bearing: camera.bearing ?? 0,
  };
}

// The MapLibre method and its options. "fly" and "ease" are animated over
// the camera's `duration_ms`; "jump", and every move when the reader prefers
// reduced motion, is a cut. The page handles reduced motion itself, so an
// animated move is marked essential for MapLibre.
export function cameraCall(camera, reducedMotion) {
  if (reducedMotion || !["fly", "ease"].includes(camera.mode)) {
    return { method: "jumpTo", options: position(camera) };
  }

  return {
    method: camera.mode === "fly" ? "flyTo" : "easeTo",
    options: { ...position(camera), duration: camera.duration_ms ?? 2000, essential: true },
  };
}

// The camera fitted to `frame`: `{width, height, padding}`, the padding
// being what covers the chart (the text column). The camera's center lands
// in the middle of what stays visible.
export function fitFrame(camera, frame) {
  const { top, right, bottom, left } = frame.padding;
  const width = Math.max(1, frame.width - left - right);
  const height = Math.max(1, frame.height - top - bottom);
  const offset = Math.log2(Math.min(width / REFERENCE.width, height / REFERENCE.height));
  const clamped = Math.min(ZOOM_RANGE[1], Math.max(ZOOM_RANGE[0], offset));

  return {
    ...camera,
    zoom: Math.round((camera.zoom + clamped) * 1e6) / 1e6,
    padding: frame.padding,
  };
}

// On a phone, the padding at the foot of the chart's frame that keeps the
// drawing in the band the text leaves clear: the lower 45 % of the frame,
// or, where a stage pins a note at the foot of the screen (`note`: its
// height and its distance from the screen's foot), all the frame below the
// note's top and a little more. At least 160 px are left to draw in.
const TEXT_SHARE = 0.45;
const NOTE_GAP = 12;
const MIN_BAND = 160;

export function drawingBand({ frameTop, frameBottom, viewport, note = null }) {
  const height = frameBottom - frameTop;
  let bottom = Math.round(height * TEXT_SHARE);
  if (note) {
    const noteTop = viewport - note.inset - note.height;
    bottom = Math.max(bottom, Math.round(frameBottom - noteTop + NOTE_GAP));
  }
  return Math.min(bottom, height - MIN_BAND);
}

// Where that band starts: below the storm's readout, which stands at the
// head of the frame, where the chapter shows it (`readout` is its foot, in
// pixels down the frame, or 0), but never so low that less than a sliver
// is left above the band's `bottom` padding.
export function bandTop({ inset, readout, height, bottom }) {
  const top = readout > 0 ? Math.max(inset, Math.round(readout + NOTE_GAP)) : inset;
  return Math.min(top, height - bottom - MIN_BAND);
}

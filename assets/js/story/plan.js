// What the chart shows at each point of the story: its valid time, how far
// the track is plotted in pencil and inked, which camera frames it, and the
// state of the race weekend. Pure.
//
// The cover is the chart valid on Thursday 10 October, the track plotted in
// pencil up to then. Chapter 1 inks it from the storm's genesis to that
// time; later chapters carry the ink on as their own time runs. A chapter
// with no plan of its own holds the chart where the storm ended for this
// story (the extension point for chapters 3 to 6: add an entry here, and a
// drawing in `../chart`).

const at = (iso) => Date.parse(iso);

const GENESIS = at("2019-10-04T12:00:00Z");
const COVER_TIME = at("2019-10-10T00:00:00Z"); // Thu 10 Oct, 09:00 JST
const CALL_TIME = at("2019-10-11T00:00:00Z"); // Fri 11 Oct, 09:00 JST: "that morning"
const HELD_TIME = at("2019-10-13T00:00:00Z"); // Sun 13 Oct, 09:00 JST

// Thursday 10 to the end of Sunday 13 October, Japan time.
const WEEKEND = [at("2019-10-09T15:00:00Z"), at("2019-10-13T15:00:00Z")];

// Each chapter's `time` runs over its `span` of progress (all of it by
// default). Its `stages` switch the camera, and the storm's readout, from a
// progress on; `circuit` is the stretch of progress over which the circuit
// is drawn.
const PLANS = {
  cover: { time: [COVER_TIME, COVER_TIME], ink: false, camera: "cover", readout: false },
  "a-storm-the-size-of-a-country": { time: [GENESIS, COVER_TIME] },
  "friday-the-call": {
    time: [COVER_TIME, at("2019-10-11T03:00:00Z")],
    span: [0, 0.45],
    stages: [
      { from: 0, camera: "regional" },
      { from: 0.45, camera: "content", readout: false },
    ],
    circuit: [0.5, 0.85],
  },
  "saturday-the-empty-circuit": { time: [at("2019-10-11T03:00:00Z"), at("2019-10-12T09:00:00Z")] },
  "where-the-storm-landed": { time: [at("2019-10-12T09:00:00Z"), HELD_TIME] },
};

// The storm has gone: its track stays, without its winds.
const HELD = { time: [HELD_TIME, HELD_TIME], readout: false, rings: false };

// Cameras of the chart's own, beside the cover's and the chapters' (which
// the page carries in `data-camera`): Suzuka with the storm to its south.
export const CAMERAS = {
  regional: {
    center: [138.4, 27.2],
    zoom: 4.85,
    pitch: 0,
    bearing: 0,
    duration_ms: 3000,
    mode: "ease",
  },
};

const clamp01 = (value) => Math.min(1, Math.max(0, value));

function stretch(progress, [from, to]) {
  if (to <= from) return progress >= to ? 1 : 0;
  return clamp01((progress - from) / (to - from));
}

// The chart at `progress` (0 to 1) through a section. With `finished`, for
// readers who prefer reduced motion, nothing is drawn by scrolling: each
// stage shows its drawing complete.
export function chartState(sectionId, progress, { finished = false } = {}) {
  const plan = PLANS[sectionId] ?? HELD;
  const p = clamp01(progress);
  const [from, to] = plan.time;
  const time = from + (to - from) * (finished ? 1 : stretch(p, plan.span ?? [0, 1]));
  const stage = plan.stages?.filter((each) => p >= each.from).at(-1) ?? {};

  let circuit = 0;
  if (plan.circuit) circuit = finished ? Number(p >= plan.circuit[0]) : stretch(p, plan.circuit);

  return {
    time,
    inked: plan.ink === false ? null : time,
    // Thursday's chart stays plotted in pencil under the ink.
    plotted: Math.max(time, COVER_TIME),
    camera: stage.camera ?? plan.camera ?? "content",
    circuit,
    readout: stage.readout ?? plan.readout ?? true,
    rings: plan.rings ?? true,
    called: time >= CALL_TIME,
  };
}

// Where `time` falls on the race weekend's scale, 0 at the start of
// Thursday 10 October and 1 at the end of Sunday 13 October, Japan time.
export function weekendPosition(time) {
  const [start, end] = WEEKEND;
  return clamp01((time - start) / (end - start));
}

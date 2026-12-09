// What the chart shows at each point of the story: its valid time, how far
// the track is plotted in pencil and inked, which camera frames it, what is
// marked on it and the state of the race weekend. Pure.
//
// The cover is the chart valid on Thursday 10 October, the track plotted in
// pencil up to then. Chapter 1 inks it from the storm's genesis to that
// time; later chapters carry the ink on as their own time runs. A chapter
// with no plan of its own holds the chart where the storm ended for this
// story (the extension point: add an entry here, and a drawing in
// `../chart` or a record in `../figures`).
//
// A chapter's time is a list of keyframes `[at, time]`, linear between
// them. `at` is a progress through the chapter (0 to 1) or the name of a
// mark the runtime measures in the page: `p2`, `p3` where the chapter's
// second and third paragraphs reach the reading line, `stage:start` and
// `stage:end` where its pinned record starts and stops being scrolled
// through. So a record draws while it is pinned in view, whatever the
// screen.

const at = (iso) => Date.parse(iso);

const GENESIS = at("2019-10-04T12:00:00Z");
const COVER_TIME = at("2019-10-10T00:00:00Z"); // Thu 10 Oct, 09:00 JST
const CALL_TIME = at("2019-10-11T00:00:00Z"); // Fri 11 Oct, 09:00 JST: "that morning"
const HELD_TIME = at("2019-10-13T00:00:00Z"); // Sun 13 Oct, 09:00 JST
const FRIDAY_NOON = at("2019-10-11T03:00:00Z"); // Fri 11 Oct, 12:00 JST
const SATURDAY = at("2019-10-11T15:00:00Z"); // Sat 12 Oct, 00:00 JST
const SATURDAY_LATE = at("2019-10-12T14:50:00Z"); // Sat 12 Oct, 23:50 JST
// The JMA's best-track line that carries the landfall (18:00 JST), and the
// landfall itself, shortly before 19:00 JST.
const LANDFALL_LINE = at("2019-10-12T09:00:00Z");
const LANDFALL = at("2019-10-12T10:00:00Z");
const CHIKUMA_RECORD = at("2019-10-12T18:20:00Z"); // Sun 13 Oct, 03:20 JST

// Where the marks fall before the runtime has measured them.
const DEFAULT_MARKS = { p2: 0.35, p3: 0.7, "stage:start": 0.45, "stage:end": 0.75 };

// Thursday 10 to the end of Sunday 13 October, Japan time.
const WEEKEND = [at("2019-10-09T15:00:00Z"), at("2019-10-13T15:00:00Z")];

// Each chapter's `time` is its keyframes: chapter 2 ends where Saturday
// begins, chapter 3 is Saturday, chapter 4 runs from the landfall to the
// Chikuma's record. Its `stages` switch the camera, the storm's readout and
// its rings, from a progress or mark on; `circuit` is the stretch over which
// the circuit is drawn, `lap` the one over which the reconstructed lap runs.
// `approach` draws the storm's closest approach to the circuit once the
// chart reaches it; `places` marks the places the storm struck, in place of
// the JMA's milestones; `milestonesBefore` keeps back the milestones a later
// chapter tells; `ringNote` sets the legend's note on the wind rings beside
// their labels.
const PLANS = {
  cover: { time: [[0, COVER_TIME]], ink: false, camera: "cover", readout: false },
  "a-storm-the-size-of-a-country": { time: [[0, GENESIS], [1, COVER_TIME]] },
  "friday-the-call": {
    time: [[0, COVER_TIME], [0.45, FRIDAY_NOON], [1, SATURDAY]],
    stages: [
      { from: 0, camera: "regional" },
      { from: 0.45, camera: "content", readout: false },
    ],
    circuit: [0.5, 0.85],
  },
  "saturday-the-empty-circuit": {
    time: [[0, SATURDAY], ["stage:start", SATURDAY], ["stage:end", SATURDAY_LATE]],
    approach: true,
    ringNote: true,
    milestonesBefore: LANDFALL_LINE,
    // The weather stations of its records, Yokkaichi and Hakone; on a
    // phone they would crowd the circuit's name, and are not marked.
    places: "stations",
    placesNarrow: false,
  },
  "where-the-storm-landed": {
    time: [[0, LANDFALL], ["stage:start", LANDFALL], ["stage:end", CHIKUMA_RECORD]],
    stages: [
      { from: 0, camera: "content" },
      { from: "p2", camera: "chikuma", rings: false },
    ],
    places: true,
  },
  "sunday-10-am": {
    time: [[0, HELD_TIME]],
    readout: false,
    rings: false,
    circuit: [0, 0],
    lap: ["stage:start", "stage:end"],
  },
};

// The storm has gone: its track stays, without its winds.
const HELD = { time: [[0, HELD_TIME]], readout: false, rings: false };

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
  // The Chikuma in Nagano: the Tategahana gauge and the Hoyasu breach.
  chikuma: {
    center: [138.29, 36.705],
    zoom: 11.2,
    pitch: 0,
    bearing: 0,
    duration_ms: 3500,
    mode: "ease",
  },
};

const clamp01 = (value) => Math.min(1, Math.max(0, value));

function stretch(progress, [from, to]) {
  if (to <= from) return progress >= to ? 1 : 0;
  return clamp01((progress - from) / (to - from));
}

// A keyframe's or stage's progress: a number, or a mark as measured (else
// its default).
const resolve = (at, marks) => (typeof at === "number" ? at : (marks?.[at] ?? DEFAULT_MARKS[at] ?? 0));

// The time at `progress` along keyframes `[[at, time], ...]`, held before the
// first and after the last.
function timeAt(keyframes, progress, marks) {
  const points = keyframes.map(([mark, time]) => [resolve(mark, marks), time]);
  if (progress <= points[0][0]) return points[0][1];

  for (let i = 1; i < points.length; i++) {
    const [p1, t1] = points[i];
    if (progress <= p1) {
      const [p0, t0] = points[i - 1];
      return p1 <= p0 ? t1 : t0 + (t1 - t0) * ((progress - p0) / (p1 - p0));
    }
  }
  return points.at(-1)[1];
}

// The chart at `progress` (0 to 1) through a section, given the `marks` the
// runtime measured in it. With `finished`, for readers who prefer reduced
// motion, nothing is drawn by scrolling: each stage shows its drawing
// complete and the chapter's records stand at their end. On a phone
// (`narrow`) a chapter whose records pin at the foot of the screen leaves
// the chart too little room for the readout too: the records, and the
// weekend's scale, keep the time.
export function chartState(sectionId, progress, { finished = false, marks = {}, narrow = false } = {}) {
  const plan = PLANS[sectionId] ?? HELD;
  const p = clamp01(progress);
  const time = finished ? plan.time.at(-1)[1] : timeAt(plan.time, p, marks);
  const stage = plan.stages?.filter((each) => p >= resolve(each.from, marks)).at(-1) ?? {};
  const span = (range) => range.map((at) => resolve(at, marks));

  let circuit = 0;
  if (plan.circuit) circuit = finished ? Number(p >= plan.circuit[0]) : stretch(p, plan.circuit);

  let lap = null;
  if (plan.lap) lap = finished ? 1 : stretch(p, span(plan.lap));

  return {
    time,
    inked: plan.ink === false ? null : time,
    // Thursday's chart stays plotted in pencil under the ink.
    plotted: Math.max(time, COVER_TIME),
    camera: stage.camera ?? plan.camera ?? "content",
    circuit,
    lap,
    readout: !(narrow && "stage:start" in marks) && (stage.readout ?? plan.readout ?? true),
    rings: stage.rings ?? plan.rings ?? true,
    approach: plan.approach ?? false,
    ringNote: plan.ringNote ?? false,
    places: (narrow && "placesNarrow" in plan ? plan.placesNarrow : plan.places) ?? false,
    milestones: !plan.places,
    milestonesBefore: plan.milestonesBefore ?? Infinity,
    called: time >= CALL_TIME,
  };
}

// Whether the storm's readout shows at some point of a section, so that
// on a phone the camera keeps clear of it there.
export function showsReadout(sectionId) {
  const plan = PLANS[sectionId] ?? HELD;
  const shown = (stage) => stage.readout ?? plan.readout ?? true;
  return plan.stages ? plan.stages.some(shown) : shown({});
}

// Where `time` falls on the race weekend's scale, 0 at the start of
// Thursday 10 October and 1 at the end of Sunday 13 October, Japan time.
export function weekendPosition(time) {
  const [start, end] = WEEKEND;
  return clamp01((time - start) / (end - start));
}

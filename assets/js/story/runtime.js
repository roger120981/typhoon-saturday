// The story in the browser: where the reader is, what the chart shows
// there, and the controls in the margin.
//
// Scrolling never goes through Hologram, where every action renders the
// page again. One animation frame per change of scroll position reads
// `scrollY` (sections are measured on resize only), works out the chart's
// state for that point of the story (`plan.js`), moves the camera when the
// state asks for another one and redraws the chart and the records pinned
// in the chapters' stages. The map's own `move`
// events redraw it too, in the map's frame, so the drawings stay pinned to
// it while the camera moves. The page's `:enter_chapter` action is
// dispatched only when the chapter changes.
//
// Extension points: a chapter's chart time, camera stages and drawing
// progress live in `plan.js`; a new drawing is a `create…({sheet, …})` with
// a `draw(state, env)`, added to `layers` below; a new record is an entry
// in `../figures/records.js`.
//
// The plan's marks are measured here with the sections: where each
// chapter's notes (`data-mark`) reach the reading line, and the stretch over
// which its stage's note (`data-stage`) stays pinned, as progress through
// the chapter.

import { createDirector } from "../chart/director.js";
import { createGraticule } from "../chart/graticule_layer.js";
import { createPlaces } from "../chart/places.js";
import { createStorm } from "../chart/storm.js";
import { createSuzuka } from "../chart/suzuka.js";
import { parseTrack } from "../chart/track.js";
import { svg } from "../chart/svg.js";
import { createRecords } from "../figures/records.js";
import { createNarration } from "../narration/player.js";
import { createUnitsSwitch } from "../units_switch.js";
import { createDayscale } from "./dayscale.js";
import { CAMERAS, chartState } from "./plan.js";
import { locate } from "./scroll.js";

const MAP_CID = "story-map";
const READING_LINE = 0.5;
const WIDE = "(min-width: 64rem)";

const nextFrame = () => new Promise((resolve) => requestAnimationFrame(resolve));

// Hologram's first render adopts the server's page and removes what it does
// not render itself, so nothing is drawn before it. holo_map boots the map
// from an action, after that render: once the map's style is in, with its
// graticule source, the page is Hologram's and the chart can be drawn.
async function ready() {
  for (;;) {
    const map = window.HoloMap?.map?.(MAP_CID);
    if (map?.getSource("graticule")) return map;
    await nextFrame();
  }
}

async function dataset(key) {
  const response = await fetch(`/data/${key}.json`);
  if (!response.ok) throw new Error(`/data/${key}.json: ${response.status}`);
  return response.json();
}

function hatching(sheet) {
  const defs = svg("defs", {}, sheet);
  const pattern = svg(
    "pattern",
    { id: "hatch", width: 5, height: 5, patternUnits: "userSpaceOnUse", patternTransform: "rotate(45)" },
    defs,
  );
  svg("line", { class: "hatch-line", x1: 0, y1: 0, x2: 0, y2: 5 }, pattern);
}

async function layersFor(chart) {
  const [track, circuit, places, approach] = await Promise.allSettled([
    dataset("hagibis_track_jtwc"),
    dataset("suzuka_circuit"),
    dataset("places"),
    dataset("closest_approach"),
  ]);
  const layers = [];

  // The places lie beneath the storm on the sheet, but are lettered after
  // it, clear of what it has drawn.
  const marked = createPlaces({
    sheet: chart.sheet,
    approach: approach.status === "fulfilled" ? approach.value.geojson : null,
    places: places.status === "fulfilled" ? places.value.geojson : null,
  });

  if (track.status === "fulfilled") {
    layers.push(
      createStorm({
        ...chart,
        fixes: parseTrack(track.value.track),
        milestones: track.value.milestones?.milestones ?? [],
      }),
    );
  }
  layers.push(marked);

  if (circuit.status === "fulfilled" && places.status === "fulfilled") {
    const features = circuit.value.geojson.features;
    const line = features.find((feature) => feature.properties.role === "centreline");
    const pit = features.find((feature) => feature.properties.role === "pit_lane");
    const place = places.value.geojson.features.find((feature) => feature.properties.id === "suzuka_circuit");

    layers.unshift(
      createSuzuka({
        sheet: chart.sheet,
        point: place.geometry.coordinates,
        centreline: line.geometry.coordinates,
        pitLane: pit.geometry.coordinates,
        startFinish: line.properties.start_finish,
      }),
    );
  }

  return layers;
}

// Where the chapter's marks fall, as progress through it (`plan.js`): each
// note's top at the reading line, and the stretch its stage's note stays
// pinned at the foot of the screen (`position: sticky`) while the stage's
// run scrolls past.
function marksOf(node, top, height, viewport) {
  const progress = (y) => (y + viewport * READING_LINE - top) / height;
  const marks = {};

  for (const note of node.querySelectorAll("[data-mark]")) {
    marks[note.dataset.mark] = (note.getBoundingClientRect().top + window.scrollY - top) / height;
  }

  const stage = node.querySelector("[data-stage]");
  const note = stage?.querySelector("[data-stage-note]");
  if (stage && note) {
    const stageTop = stage.getBoundingClientRect().top + window.scrollY;
    const run = stage.querySelector(".stage__run").getBoundingClientRect().height;
    const inset = parseFloat(getComputedStyle(note).bottom) || 0;
    const pinned = stageTop + note.getBoundingClientRect().height + inset - viewport;
    marks["stage:start"] = progress(pinned);
    marks["stage:end"] = progress(pinned + run);
  }

  return marks;
}

export async function start(doc = document) {
  const map = await ready();
  const reduced = window.matchMedia("(prefers-reduced-motion: reduce)");
  const wide = window.matchMedia(WIDE);

  const chart = {
    sheet: doc.querySelector("[data-chart-sheet]"),
    notes: doc.querySelector("[data-chart-notes]"),
    margin: doc.querySelector("[data-chart-margin]"),
  };
  const windowNode = doc.querySelector(".chart__window");
  const sections = [...doc.querySelectorAll("[data-section]")].map((node) => ({
    id: node.dataset.section,
    node,
    camera: JSON.parse(node.dataset.camera),
  }));

  hatching(chart.sheet);

  const director = createDirector(map);
  const graticule = createGraticule({ map, margin: chart.margin });
  const dayscale = createDayscale(doc.querySelector(".dayscale"));
  const units = createUnitsSwitch(doc, () => {
    layers.forEach((layer) => layer.refresh?.());
    draw();
  });

  let layers = [];
  let layout = null;
  let state = null;
  let place = null;
  let chapterId = null;
  let scheduled = false;

  function measure() {
    const scrollY = window.scrollY;
    const box = windowNode.getBoundingClientRect();
    const edge = (selector) => (doc.querySelector(selector)?.getBoundingClientRect().right ?? box.left) - box.left;
    const inset = wide.matches ? 24 : 12;
    const padding = (left) => ({ top: inset, right: inset, bottom: inset, left: wide.matches ? left + inset : inset });

    layout = {
      viewport: window.innerHeight,
      frame: { width: box.width, height: box.height },
      offset: { left: box.left, top: box.top },
      padding: {
        cover: padding(edge(".cover__title")),
        chapter: padding(edge(".chapter .note")),
      },
      sections: sections.map(({ id, node }) => {
        const rect = node.getBoundingClientRect();
        const top = rect.top + scrollY;
        return { id, top, height: rect.height, marks: marksOf(node, top, rect.height, window.innerHeight) };
      }),
    };
  }

  const frameFor = (id) => ({
    ...layout.frame,
    padding: id === "cover" ? layout.padding.cover : layout.padding.chapter,
  });

  // Whether a point of the sheet lies over water, for a label's knockout.
  const isWater = ({ x, y }) => map.queryRenderedFeatures([x, y], { layers: ["water"] }).length > 0;

  const project = ([lng, lat]) => {
    const point = map.project([lng, lat]);
    return [point.x, point.y];
  };

  // Redraws the chart for the current state: on each frame of the camera
  // and after each change of scroll position.
  function draw() {
    if (!state) return;
    const env = {
      project,
      isWater,
      frame: layout.frame,
      zoom: map.getZoom(),
      units: units.current(),
      reducedMotion: reduced.matches,
      drawn: { taken: [], paths: [] },
    };
    for (const layer of layers) layer.draw(state, env);
    graticule.update(layout);
  }

  function update() {
    scheduled = false;
    place = locate(layout.sections, window.scrollY + layout.viewport * READING_LINE);
    if (!place) return;

    const marks = layout.sections[place.index].marks;
    state = chartState(place.id, place.progress, { finished: reduced.matches, marks });

    if (place.id !== chapterId) {
      chapterId = place.id;
      if (place.id !== "cover") window.Hologram?.dispatchAction?.("enter_chapter", "page", { chapter_id: place.id });
    }

    const section = sections[place.index];
    const camera = CAMERAS[state.camera] ?? section.camera;
    director.to(`${place.id}:${state.camera}`, camera, frameFor(place.id), reduced.matches);

    dayscale.update(state);
    draw();
  }

  function schedule() {
    if (scheduled) return;
    scheduled = true;
    requestAnimationFrame(update);
  }

  // Fonts arriving, a transcript opening or the window changing size: the
  // sections are measured again, and the camera refitted if the chart's
  // frame changed.
  function resize() {
    const before = JSON.stringify([layout.frame, layout.padding]);
    measure();
    if (place && JSON.stringify([layout.frame, layout.padding]) !== before) director.refit(frameFor(place.id));
    schedule();
  }

  measure();
  update();

  layers = await layersFor(chart);
  draw();

  // The records come after the chart, and draw on with it.
  layers.push(await createRecords({ root: doc, dataset }));
  measure();
  draw();

  map.on("move", draw);
  window.addEventListener("scroll", schedule, { passive: true });
  window.addEventListener("resize", resize);
  new ResizeObserver(resize).observe(doc.querySelector("main"));

  createNarration({
    root: doc,
    currentChapter: () => (chapterId === "cover" ? null : chapterId),
    goToChapter: (id) => {
      doc.getElementById(id)?.scrollIntoView({ behavior: reduced.matches ? "auto" : "smooth" });
    },
  });
}

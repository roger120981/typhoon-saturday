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

import { bandTop, drawingBand } from "../chart/camera.js";
import { createDirector } from "../chart/director.js";
import { createGraticule } from "../chart/graticule_layer.js";
import { createLapControl, createLapLayer, parseLap } from "../chart/lap.js";
import { createPlaces } from "../chart/places.js";
import { createStorm } from "../chart/storm.js";
import { createSuzuka } from "../chart/suzuka.js";
import { parseTrack } from "../chart/track.js";
import { svg } from "../chart/svg.js";
import { createRecords } from "../figures/records.js";
import { createTimeline } from "../figures/timeline.js";
import { createNarration } from "../narration/player.js";
import { createUnitsSwitch } from "../units_switch.js";
import { createDayscale } from "./dayscale.js";
import { CAMERAS, chartState, showsReadout } from "./plan.js";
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

// Each dataset is fetched once, whichever layer asks for it first.
const datasets = new Map();

function dataset(key) {
  if (!datasets.has(key)) {
    datasets.set(
      key,
      fetch(`/data/${key}.json`).then((response) => {
        if (!response.ok) throw new Error(`/data/${key}.json: ${response.status}`);
        return response.json();
      }),
    );
  }
  return datasets.get(key);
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
  const [track, circuit, places, approach, lapData] = await Promise.allSettled([
    dataset("hagibis_track_jtwc"),
    dataset("suzuka_circuit"),
    dataset("places"),
    dataset("closest_approach"),
    dataset("suzuka_lap_trace"),
  ]);
  const layers = [];

  // The places lie beneath the storm on the sheet. The closest approach is
  // drawn before it, the places struck after it, each clear of what was
  // drawn before.
  const fixes = track.status === "fulfilled" ? parseTrack(track.value.track) : [];
  const marked = createPlaces({
    sheet: chart.sheet,
    approach: approach.status === "fulfilled" ? approach.value.geojson : null,
    places: places.status === "fulfilled" ? places.value.geojson : null,
    track: fixes.map((fix) => fix.position),
  });

  layers.push(marked.approach);
  if (track.status === "fulfilled") {
    layers.push(
      createStorm({
        ...chart,
        fixes,
        milestones: track.value.milestones?.milestones ?? [],
      }),
    );
  }
  layers.push(marked.struck);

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

  const lap = lapData.status === "fulfilled" ? parseLap(lapData.value) : null;
  if (lap) layers.push(createLapLayer({ sheet: chart.sheet, lap }));

  return { layers, lap };
}

// The Play lap button: plays the reconstructed lap in real time, pauses
// it, and says which it will do. `redraw` draws the chart again; while the
// lap plays it is called on every frame.
function lapButton(doc, control, redraw) {
  const button = doc.querySelector("[data-lap-play]");
  if (!button) return { sync() {} };
  const label = button.querySelector("span:last-child");

  const sync = () => {
    const playing = control.playing;
    if (button.getAttribute("aria-pressed") === String(playing)) return;
    button.setAttribute("aria-pressed", String(playing));
    if (label) label.textContent = playing ? "Pause lap" : "Play lap";
  };

  const frame = () => {
    redraw();
    sync();
    if (control.playing) requestAnimationFrame(frame);
  };

  return {
    sync,
    bind(shown) {
      button.addEventListener("click", () => {
        control.press(performance.now(), shown());
        sync();
        if (control.playing) requestAnimationFrame(frame);
        else redraw();
      });
    },
  };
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
    ringNote: doc.querySelector("[data-rings-note]"),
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
  let lapControl = null;
  let lapPlay = null;

  function measure() {
    const scrollY = window.scrollY;
    const box = windowNode.getBoundingClientRect();
    const edge = (selector) => (doc.querySelector(selector)?.getBoundingClientRect().right ?? box.left) - box.left;
    const inset = wide.matches ? 24 : 12;
    const viewport = window.innerHeight;
    const padding = (left) => ({ top: inset, right: inset, bottom: inset, left: wide.matches ? left + inset : inset });

    // On a phone the text crosses the whole chart: the camera fits the
    // band above it, or above a stage's pinned note, and below the storm's
    // readout where the section shows it (a pinned note takes its place:
    // see `chartState`). The readout is measured shown, and hidden again
    // before anything paints.
    const readoutNode = doc.querySelector(".readout");
    let readoutFoot = 0;
    if (readoutNode && !wide.matches) {
      const hidden = readoutNode.hidden;
      readoutNode.hidden = false;
      readoutFoot = readoutNode.getBoundingClientRect().bottom - box.top;
      readoutNode.hidden = hidden;
    }
    const band = (id, node) => {
      const note = node?.querySelector("[data-stage-note]");
      const pinned = note && {
        height: note.getBoundingClientRect().height,
        inset: parseFloat(getComputedStyle(note).bottom) || 0,
      };
      const bottom = drawingBand({ frameTop: box.top, frameBottom: box.bottom, viewport, note: pinned });
      const readout = showsReadout(id) && !pinned ? readoutFoot : 0;
      return { ...padding(0), top: bandTop({ inset, readout, height: box.height, bottom }), bottom };
    };

    // The cover's title stands at the head of the chart and its key in one
    // line at the foot: the camera fits between them.
    const coverBand = () => {
      const title = doc.querySelector(".cover__title")?.getBoundingClientRect();
      const strip = doc.querySelector(".cover__strip")?.getBoundingClientRect();
      const below = title ? title.bottom + scrollY - box.top + inset : inset;
      const above = strip?.height ? box.bottom - (strip.top + scrollY) + inset : inset;
      const top = Math.min(Math.max(inset, Math.round(below)), box.height - 160);
      return { ...padding(0), top, bottom: Math.min(Math.max(inset, Math.round(above)), box.height - top - 160) };
    };

    layout = {
      viewport,
      frame: { width: box.width, height: box.height },
      offset: { left: box.left, top: box.top },
      padding: {
        cover: padding(edge(".cover__title")),
        chapter: padding(edge(".chapter .note")),
        narrow: wide.matches
          ? null
          : Object.fromEntries(sections.map(({ id, node }) => [id, id === "cover" ? coverBand() : band(id, node)])),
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
    padding: layout.padding.narrow?.[id] ?? (id === "cover" ? layout.padding.cover : layout.padding.chapter),
  });

  // On a phone the text crosses the chart: what it covers of it, on the
  // sheet (the cover's title and key, a chapter's notes), for the chart's
  // lettering to keep clear of.
  const covered = () => {
    if (wide.matches || !place) return [];
    const { left, top } = layout.offset;
    const node = sections[place.index].node;
    return [...node.querySelectorAll(place.id === "cover" ? ".cover__title, .cover__strip" : ".note")]
      .map((node) => node.getBoundingClientRect())
      .filter((rect) => rect.bottom > top && rect.top < top + layout.frame.height)
      .map((rect) => ({ left: rect.left - left, right: rect.right - left, top: rect.top - top, bottom: rect.bottom - top }));
  };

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
    const played = lapControl?.at(performance.now());
    const shown = played === null || played === undefined || state.lap === null ? state : { ...state, lap: played };
    const cover = place?.id === "cover";
    const hidden = state.ringNote || cover ? covered() : [];
    const env = {
      project,
      isWater,
      frame: layout.frame,
      band: frameFor(place?.id ?? "cover").padding,
      covered: hidden,
      zoom: map.getZoom(),
      units: units.current(),
      reducedMotion: reduced.matches,
      // On the cover the labels keep off its title and key.
      drawn: { taken: cover ? [...hidden] : [], paths: [] },
    };
    for (const layer of layers) layer.draw(shown, env);
    graticule.update(layout);
  }

  function update() {
    scheduled = false;
    place = locate(layout.sections, window.scrollY + layout.viewport * READING_LINE);
    if (!place) return;

    const marks = layout.sections[place.index].marks;
    state = chartState(place.id, place.progress, { finished: reduced.matches, marks, narrow: !wide.matches });

    // Scrolling takes the lap back from a paused or finished play;
    // leaving its chapter stops it.
    if (place.id !== chapterId) lapControl?.stop();
    else lapControl?.scrolled();
    lapPlay?.sync();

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

  const prepared = await layersFor(chart);
  layers = prepared.layers;
  if (prepared.lap) {
    lapControl = createLapControl(prepared.lap.duration);
    lapPlay = lapButton(doc, lapControl, draw);
    lapPlay.bind(() => state?.lap ?? 0);
  }
  draw();

  // The records come after the chart, and draw on with it; the timeline's
  // axis is ruled beside its list.
  layers.push(await createRecords({ root: doc, dataset }));
  createTimeline(doc);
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

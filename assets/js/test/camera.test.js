import { test } from "node:test";
import assert from "node:assert/strict";

import { bandTop, cameraCall, drawingBand, fitFrame } from "../chart/camera.js";

// A chapter camera as the CMS stores it and the page renders it.
const suzuka = {
  center: [136.5327, 34.8437],
  zoom: 13.2,
  pitch: 0,
  bearing: 0,
  duration_ms: 2500,
  mode: "fly",
};
const position = { center: [136.5327, 34.8437], zoom: 13.2, pitch: 0, bearing: 0 };

test("moves the way the chapter asks: fly, ease or jump", () => {
  assert.deepEqual(cameraCall(suzuka, false), {
    method: "flyTo",
    options: { ...position, duration: 2500, essential: true },
  });
  assert.deepEqual(cameraCall({ ...suzuka, mode: "ease" }, false).method, "easeTo");
  assert.deepEqual(cameraCall({ ...suzuka, mode: "jump" }, false), {
    method: "jumpTo",
    options: position,
  });
});

test("with reduced motion, every move is a cut", () => {
  assert.deepEqual(cameraCall(suzuka, true), { method: "jumpTo", options: position });
  assert.deepEqual(cameraCall({ ...suzuka, mode: "ease" }, true).method, "jumpTo");
});

test("fits a camera written for the reference chart to the frame it has", () => {
  // The reference: 1000 by 760 pixels of chart, nothing covering it.
  const reference = { width: 1000, height: 760, padding: { top: 0, right: 0, bottom: 0, left: 0 } };
  assert.deepEqual(fitFrame(position, reference), { ...position, padding: reference.padding });

  // A phone: half the width, so one zoom level less.
  const phone = { width: 500, height: 900, padding: { top: 0, right: 0, bottom: 0, left: 0 } };
  assert.equal(fitFrame(position, phone).zoom, 12.2);

  // A desktop with a text column: the column's width does not count.
  const desktop = { width: 1440, height: 900, padding: { top: 0, right: 0, bottom: 0, left: 440 } };
  const fitted = fitFrame(position, desktop);
  assert.equal(fitted.zoom, 13.2);
  assert.deepEqual(fitted.padding, desktop.padding);

  // Never zooms in by more than half a level on a huge screen.
  const wall = { width: 5000, height: 4000, padding: { top: 0, right: 0, bottom: 0, left: 0 } };
  assert.equal(fitFrame(position, wall).zoom, 13.7);
});

test("on a phone the chart draws in the band above the text: its lower part stays clear", () => {
  // A 700 px frame with no note pinned over it: the lower 45 % is the text's.
  assert.equal(drawingBand({ frameTop: 60, frameBottom: 760, viewport: 844 }), 315);

  // A stage's note pinned at the foot covers more: the band ends above it.
  const pinned = { frameTop: 60, frameBottom: 760, viewport: 844, note: { height: 420, inset: 88 } };
  assert.equal(drawingBand(pinned), 760 - (844 - 88 - 420) + 12);

  // Never more than the frame less a sliver to draw in.
  const tall = { frameTop: 60, frameBottom: 760, viewport: 844, note: { height: 760, inset: 88 } };
  assert.equal(drawingBand(tall), 700 - 160);
});

test("on a phone the band starts below the storm's readout where the chapter shows it", () => {
  // No readout: the band starts at the inset.
  assert.equal(bandTop({ inset: 12, readout: 0, height: 700, bottom: 315 }), 12);

  // A readout 58 px down the frame: the band starts a gap below it.
  assert.equal(bandTop({ inset: 12, readout: 58, height: 700, bottom: 315 }), 70);

  // Never so low that less than a sliver is left to draw in.
  assert.equal(bandTop({ inset: 12, readout: 300, height: 700, bottom: 315 }), 700 - 315 - 160);
});

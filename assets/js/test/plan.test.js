import { test } from "node:test";
import assert from "node:assert/strict";

import { chartState, weekendPosition } from "../story/plan.js";

const at = (iso) => Date.parse(iso);

test("the cover is the chart valid on Thursday 10 October, plotted in pencil", () => {
  const state = chartState("cover", 0.6);

  assert.equal(state.time, at("2019-10-10T00:00:00Z"));
  assert.equal(state.plotted, at("2019-10-10T00:00:00Z"));
  assert.equal(state.inked, null);
  assert.equal(state.camera, "cover");
  assert.equal(state.readout, false);
  assert.equal(state.called, false);
});

test("chapter 1 inks the track from genesis to the chart's valid time", () => {
  const start = chartState("a-storm-the-size-of-a-country", 0);
  const end = chartState("a-storm-the-size-of-a-country", 1);

  assert.equal(start.inked, at("2019-10-04T12:00:00Z"));
  assert.equal(end.inked, at("2019-10-10T00:00:00Z"));
  assert.equal(end.plotted, at("2019-10-10T00:00:00Z"));
  assert.equal(start.camera, "content");
  assert.equal(start.readout, true);
});

test("chapter 2 follows Friday at regional scale, then closes on the circuit", () => {
  const regional = chartState("friday-the-call", 0.2);
  const circuit = chartState("friday-the-call", 0.7);

  assert.equal(regional.camera, "regional");
  assert.equal(regional.circuit, 0);
  assert.ok(regional.inked > at("2019-10-10T00:00:00Z"));
  assert.equal(regional.plotted, regional.inked);

  assert.equal(circuit.camera, "content");
  assert.ok(circuit.circuit > 0 && circuit.circuit < 1);
  assert.equal(chartState("friday-the-call", 0.95).circuit, 1);
  assert.equal(circuit.readout, false);
});

test("Saturday is called once the chart reaches Friday morning", () => {
  assert.equal(chartState("friday-the-call", 0).called, false);
  assert.equal(chartState("friday-the-call", 0.6).called, true);
  assert.equal(chartState("saturday-the-empty-circuit", 0).called, true);
});

test("a chapter with no plan of its own holds the chart at the storm's end", () => {
  const state = chartState("it-had-happened-before", 0.5);

  assert.equal(state.inked, at("2019-10-13T00:00:00Z"));
  assert.equal(state.camera, "content");
  assert.equal(state.readout, false);
  assert.equal(state.rings, false);
  assert.equal(state.called, true);
  assert.equal(chartState("cover", 0).rings, true);
});

test("the race weekend's scale runs Thursday to Sunday, Japan time", () => {
  assert.equal(weekendPosition(at("2019-10-09T15:00:00Z")), 0); // Thu 00:00 JST
  assert.equal(weekendPosition(at("2019-10-11T15:00:00Z")), 0.5); // Sat 00:00 JST
  assert.equal(weekendPosition(at("2019-10-13T15:00:00Z")), 1); // Mon 00:00 JST
  assert.equal(weekendPosition(at("2019-10-04T12:00:00Z")), 0);
  assert.equal(weekendPosition(at("2019-10-20T00:00:00Z")), 1);
});

test("with reduced motion, each chapter shows its finished drawing", () => {
  const first = chartState("a-storm-the-size-of-a-country", 0.1, { finished: true });
  assert.equal(first.inked, at("2019-10-10T00:00:00Z"));

  assert.equal(chartState("friday-the-call", 0.2, { finished: true }).camera, "regional");
  assert.equal(chartState("friday-the-call", 0.2, { finished: true }).circuit, 0);
  assert.equal(chartState("friday-the-call", 0.55, { finished: true }).circuit, 1);
});

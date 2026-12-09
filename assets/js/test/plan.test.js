import { test } from "node:test";
import assert from "node:assert/strict";

import { chartState, showsReadout, weekendPosition } from "../story/plan.js";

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
  // It hands the day scale on to chapter 3 at Saturday's midnight.
  assert.equal(chartState("friday-the-call", 1).time, at("2019-10-11T15:00:00Z"));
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

// Chapters 3 to 5 run their time over stretches the runtime measures: where
// a note or a pinned record passes the reading line.
const marks = { p2: 0.25, p3: 0.85, "stage:start": 0.4, "stage:end": 0.7 };

test("chapter 3 is Saturday: it runs 00:00 to 23:50 JST over its records", () => {
  const start = chartState("saturday-the-empty-circuit", 0, { marks });
  const records = chartState("saturday-the-empty-circuit", 0.4, { marks });
  const midday = chartState("saturday-the-empty-circuit", 0.55, { marks });
  const end = chartState("saturday-the-empty-circuit", 0.7, { marks });

  assert.equal(start.time, at("2019-10-11T15:00:00Z")); // Sat 00:00 JST
  assert.equal(records.time, at("2019-10-11T15:00:00Z"));
  assert.ok(Math.abs(midday.time - at("2019-10-12T02:55:00Z")) < 1000); // Sat 11:55 JST
  assert.equal(end.time, at("2019-10-12T14:50:00Z")); // Sat 23:50 JST
  assert.equal(chartState("saturday-the-empty-circuit", 1, { marks }).time, end.time);
  assert.equal(start.approach, true);
  assert.equal(start.readout, true);
});

test("without measured marks, a chapter's stretches fall back to its own defaults", () => {
  const times = [0, 0.2, 0.4, 0.6, 0.8, 1].map((p) => chartState("saturday-the-empty-circuit", p).time);

  assert.deepEqual([...times].sort((a, b) => a - b), times);
  assert.equal(times.at(-1), at("2019-10-12T14:50:00Z"));
});

test("chapter 4 runs from the landfall to the Chikuma's record, 03:20 on Sunday", () => {
  const lead = chartState("where-the-storm-landed", 0.1, { marks });
  const chikuma = chartState("where-the-storm-landed", 0.3, { marks });
  const record = chartState("where-the-storm-landed", 0.7, { marks });

  assert.equal(lead.camera, "content");
  assert.equal(lead.places, true);
  assert.equal(lead.milestones, false);
  assert.equal(lead.time, at("2019-10-12T10:00:00Z")); // Sat 19:00 JST
  assert.equal(chikuma.camera, "chikuma");
  assert.equal(record.time, at("2019-10-12T18:20:00Z")); // Sun 03:20 JST
  assert.equal(chartState("where-the-storm-landed", 1, { marks }).time, record.time);
  assert.equal(chartState("saturday-the-empty-circuit", 0.5).places, "stations");
});

test("chapter 5 runs the reconstructed lap over its pinned record", () => {
  const before = chartState("sunday-10-am", 0.2, { marks });
  const half = chartState("sunday-10-am", 0.55, { marks });
  const after = chartState("sunday-10-am", 0.9, { marks });

  assert.equal(before.lap, 0);
  assert.ok(Math.abs(half.lap - 0.5) < 1e-9);
  assert.equal(after.lap, 1);
  assert.equal(half.circuit, 1);
  assert.equal(half.rings, false);
  assert.equal(half.readout, false);
  assert.equal(chartState("friday-the-call", 0.5).lap, null);
});

test("with reduced motion, records are complete and the lap stands finished", () => {
  assert.equal(
    chartState("saturday-the-empty-circuit", 0.05, { finished: true, marks }).time,
    at("2019-10-12T14:50:00Z"),
  );
  assert.equal(chartState("where-the-storm-landed", 0.05, { finished: true, marks }).time, at("2019-10-12T18:20:00Z"));
});

test("a chapter does not show the milestones a later chapter tells", () => {
  // Chapter 4 tells the landfall, on the JMA's best-track line of 18:00 JST.
  const landfall = at("2019-10-12T09:00:00Z");
  const saturday = chartState("saturday-the-empty-circuit", 1, { finished: true, marks });

  assert.ok(saturday.time > landfall);
  assert.ok(saturday.milestonesBefore <= landfall);
  assert.equal(chartState("friday-the-call", 0.3).milestonesBefore, Infinity);
  assert.equal(chartState("it-had-happened-before", 0.3).milestonesBefore, Infinity);
  assert.equal(chartState("sunday-10-am", 0.1, { finished: true, marks }).lap, 1);
});

test("close in on the Chikuma, the storm's rings stand aside", () => {
  const marks = { p2: 0.3, "stage:start": 0.4, "stage:end": 0.7 };
  assert.equal(chartState("where-the-storm-landed", 0.1, { marks }).rings, true);
  assert.equal(chartState("where-the-storm-landed", 0.5, { marks }).rings, false);
});

test("knows which sections show the storm's readout at some point", () => {
  assert.equal(showsReadout("cover"), false);
  assert.equal(showsReadout("a-storm-the-size-of-a-country"), true);
  assert.equal(showsReadout("friday-the-call"), true);
  assert.equal(showsReadout("saturday-the-empty-circuit"), true);
  assert.equal(showsReadout("sunday-10-am"), false);
  assert.equal(showsReadout("it-had-happened-before"), false);
});

test("on a phone a chapter's pinned records take the readout's place", () => {
  const marks = { "stage:start": 0.4, "stage:end": 0.8 };

  assert.equal(chartState("saturday-the-empty-circuit", 0.5, { marks }).readout, true);
  assert.equal(chartState("saturday-the-empty-circuit", 0.5, { marks, narrow: true }).readout, false);
  assert.equal(chartState("saturday-the-empty-circuit", 0.1, { marks, narrow: true }).readout, false);

  // A chapter without records pinned keeps it.
  assert.equal(chartState("a-storm-the-size-of-a-country", 0.5, { narrow: true }).readout, true);
});

test("chapter 3 notes by the wind rings what they are", () => {
  assert.equal(chartState("saturday-the-empty-circuit", 0.5).ringNote, true);
  assert.equal(chartState("a-storm-the-size-of-a-country", 0.5).ringNote, false);
  assert.equal(chartState("where-the-storm-landed", 0.1).ringNote, false);
});

test("chapter 3 marks the two weather stations its records come from", () => {
  assert.equal(chartState("saturday-the-empty-circuit", 0.3).places, "stations");
  assert.equal(chartState("where-the-storm-landed", 0.1).places, true);
  assert.equal(chartState("friday-the-call", 0.5).places, false);
  // On a phone the stations would crowd the circuit's name: not marked.
  assert.equal(chartState("saturday-the-empty-circuit", 0.3, { narrow: true }).places, false);
  assert.equal(chartState("where-the-storm-landed", 0.1, { narrow: true }).places, true);
});

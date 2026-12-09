import { test } from "node:test";
import assert from "node:assert/strict";

import { decades, markOf, yearScale } from "../figures/timeline.js";

test("rules the years from the first event's January to the last's December", () => {
  const y = yearScale(1958, 2024, [0, 670]);

  assert.equal(y(Date.UTC(1958, 0, 1)), 0);
  assert.equal(Math.round(y(Date.UTC(2025, 0, 1))), 670);
  assert.equal(Math.round(y(Date.UTC(1991, 6, 2))), 335);
});

test("numbers the decades the axis spans", () => {
  assert.deepEqual(decades(1958, 2024), [1960, 1970, 1980, 1990, 2000, 2010, 2020]);
});

test("marks a day with a tick, a month or a year with a bracket over its span", () => {
  const y = yearScale(1958, 2024, [0, 670]);

  const day = markOf({ precision: "day", from: "2019-10-12", to: "2019-10-12" }, y);
  assert.equal(day.kind, "tick");
  assert.equal(day.from, day.to);

  const month = markOf({ precision: "month", from: "1959-12-01", to: "1959-12-31" }, y);
  assert.equal(month.kind, "bracket");
  assert.ok(month.to > month.from);

  const year = markOf({ precision: "year", from: "1962-01-01", to: "1962-12-31" }, y);
  assert.equal(year.kind, "bracket");
  assert.ok(year.to - year.from > (month.to - month.from) * 10);
  assert.equal(Math.round(year.to - year.from), 10);
});

test("a circa date is marked as such", () => {
  const y = yearScale(1958, 2024, [0, 670]);

  assert.equal(markOf({ precision: "year", from: "1962-01-01", to: "1962-12-31", circa: true }, y).circa, true);
  assert.equal(markOf({ precision: "day", from: "2019-10-12", to: "2019-10-12" }, y).circa, false);
});

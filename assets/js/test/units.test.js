import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

import { convert, display, figure, significantFigures } from "../units.js";

// The cases TyphoonSaturday.UnitsTest runs too: the page's copy is rendered
// by the server and the chart's labels by the browser, and they must agree.
const cases = JSON.parse(
  readFileSync(new URL("../../../test/fixtures/units/figures.json", import.meta.url), "utf8"),
);

for (const expected of cases.figures) {
  test(`figure ${expected.value} ${expected.unit}`, () => {
    const result = figure(expected.value, expected.unit);

    assert.equal(result.original, expected.original);
    assert.equal(result.us, expected.us);
    assert.equal(result.metric, expected.metric);
    assert.equal(result.unit, expected.unit);
  });
}

for (const expected of cases.displays) {
  test(`display ${expected.value} ${expected.unit} in ${expected.system} units`, () => {
    assert.equal(display(figure(expected.value, expected.unit), expected.system), expected.text);
  });
}

for (const { value, from, to, result } of cases.conversions) {
  test(`convert ${value} ${from} to ${to} and back`, () => {
    assert.ok(Math.abs(convert(value, from, to) - result) < 1e-9);
    assert.ok(Math.abs(convert(result, to, from) - value) < 1e-9);
  });
}

test("a figure read from data takes a number as well as text", () => {
  assert.equal(figure(160, "kt").us, "184 mph");
  assert.equal(figure(1250, "km").value, 1250);
});

test("counts significant figures as written", () => {
  assert.equal(significantFigures("190"), 2);
  assert.equal(significantFigures("0.50"), 2);
  assert.equal(significantFigures("12.46"), 4);
  assert.equal(significantFigures("1,250"), 3);
});

test("refuses unknown units and conversions across dimensions", () => {
  assert.throws(() => figure("12", "furlong"));
  assert.throws(() => convert(1, "mm", "hPa"));
});

// The units switch in the margin. The reader's choice is the document's
// `data-units` (set before the first paint by boot.js), which the
// stylesheet reads to show figures in US customary or metric units, and is
// kept in localStorage for the next visit.

import { STORAGE_KEY, UNIT_SYSTEMS } from "./units_preference.js";

export function createUnitsSwitch(root, onChange) {
  const html = document.documentElement;
  const inputs = [...root.querySelectorAll('input[name="units"]')];
  const current = () => (UNIT_SYSTEMS.includes(html.dataset.units) ? html.dataset.units : "us");

  for (const input of inputs) {
    input.checked = input.value === current();

    input.addEventListener("change", () => {
      if (!input.checked) return;
      html.dataset.units = input.value;

      try {
        window.localStorage.setItem(STORAGE_KEY, input.value);
      } catch {
        // Storage can be off: the choice lasts for this visit.
      }

      onChange(input.value);
    });
  }

  return { current };
}

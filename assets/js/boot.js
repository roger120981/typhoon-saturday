// Runs before the first paint, as a blocking script in <head>: marks the
// document as scripted, so controls that need JavaScript appear, and picks
// the reader's units, so no figure switches under their eyes.
//
// Hologram's first render adopts the server's page and drops attributes its
// template does not write, these two included; an observer puts them back
// before the browser paints. A new value set later (the units switch) is
// kept as the one to restore.
import { STORAGE_KEY, preferredUnits } from "./units_preference.js";

const root = document.documentElement;
let stored = null;

try {
  stored = window.localStorage.getItem(STORAGE_KEY);
} catch {
  // Storage can be off; the language decides.
}

let units = preferredUnits(stored, window.navigator.language);

function mark() {
  if (!root.classList.contains("js")) root.classList.add("js");

  if (root.dataset.units) {
    units = root.dataset.units;
  } else {
    root.dataset.units = units;
  }
}

mark();
new MutationObserver(mark).observe(root, { attributes: true, attributeFilter: ["class", "data-units"] });

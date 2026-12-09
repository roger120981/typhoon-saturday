// Runs before the first paint, as a blocking script in <head>: marks the
// document as scripted, so controls that need JavaScript appear, and picks
// the reader's units, so no figure switches under their eyes.
import { STORAGE_KEY, preferredUnits } from "./units_preference.js";

const root = document.documentElement;
let stored = null;

try {
  stored = window.localStorage.getItem(STORAGE_KEY);
} catch {
  // Storage can be off; the language decides.
}

root.classList.add("js");
root.dataset.units = preferredUnits(stored, window.navigator.language);

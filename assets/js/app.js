// The app's own script, loaded by the layout as a classic deferred script.
// Hologram bundles the pages, holo_map and MapLibre separately.

import { start } from "./story/runtime.js";

start().catch((error) => {
  // The story reads in full without the chart.
  console.warn("The chart could not start:", error);
});

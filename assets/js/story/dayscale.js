// The race weekend's scale in the bottom margin: a cursor at the chart's
// time and, once the chart reaches the morning Saturday was called off, the
// struck Saturday in full ink.

import { weekendPosition } from "./plan.js";

export function createDayscale(root) {
  const cursor = root.querySelector("[data-dayscale-cursor]");
  let position = null;
  let called = null;

  return {
    update(state) {
      const next = weekendPosition(state.time);

      if (cursor && next !== position) {
        position = next;
        cursor.style.setProperty("--t", next.toFixed(4));
        cursor.classList.toggle("is-before", next === 0);
      }

      if (state.called !== called) {
        called = state.called;
        root.classList.toggle("is-called", called);
      }
    },
  };
}

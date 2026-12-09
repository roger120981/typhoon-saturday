// The chart's camera. Every move goes through here, so the chapters' moves
// and the moves inside a chapter (chapter 2 closing on the circuit) never
// race each other: each camera is asked for under a key, and asking again
// for the camera already in place does nothing.

import { cameraCall, fitFrame } from "./camera.js";

export function createDirector(map) {
  let current = null;

  function move(camera, frame, reducedMotion) {
    const fitted = fitFrame(camera, frame);
    const { method, options } = cameraCall(fitted, reducedMotion);
    map[method]({ ...options, padding: fitted.padding });
  }

  return {
    // `frame` is `{width, height, padding}`: the map's size and the part of
    // it the text covers.
    to(key, camera, frame, reducedMotion) {
      if (current?.key === key) return;
      current = { key, camera };
      move(camera, frame, reducedMotion);
    },

    // After a resize, the camera in place fitted again, at once.
    refit(frame) {
      if (current) move(current.camera, frame, true);
    },
  };
}

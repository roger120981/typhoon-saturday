// Which sentence of a narration is being spoken. Pure.
//
// `cues` are the transcript's segments in order, `{start, end}` in seconds.
// The current one is the last that has started: in a pause between two
// sentences the one just spoken stays current. Before the first starts,
// there is none (-1).
export function cueIndexAt(cues, time) {
  let low = 0;
  let high = cues.length - 1;
  let found = -1;

  while (low <= high) {
    const middle = (low + high) >> 1;
    if (cues[middle].start <= time) {
      found = middle;
      low = middle + 1;
    } else {
      high = middle - 1;
    }
  }

  return found;
}

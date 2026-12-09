// Where the reader is in the story. Pure.
//
// The cover and the chapters follow each other with no gap, each measured as
// `{id, top, height}` in document pixels. The reading line is a line across
// the viewport (its middle); the section it is in is the current one, and
// its progress runs from 0 as the section's top reaches the line to 1 as its
// bottom does.
export function locate(sections, line) {
  if (sections.length === 0) return null;

  let index = 0;
  for (let i = 0; i < sections.length; i++) {
    if (sections[i].top <= line) index = i;
  }

  const { id, top, height } = sections[index];
  const progress = height > 0 ? Math.min(1, Math.max(0, (line - top) / height)) : 0;

  return { index, id, progress };
}

// A stretch `[from, to]` of a chapter's progress as 0..1 of its own.
export function subProgress(progress, from, to) {
  if (to <= from) return progress >= to ? 1 : 0;
  return Math.min(1, Math.max(0, (progress - from) / (to - from)));
}

// How far through the chapters the reader is, 0 to 1, for the progress rail
// along the bar: the chapters passed and the part read of the current one.
// `place` is `locate`'s; the first of the `count` sections is the cover,
// which comes before any chapter.
export function storyProgress(place, count) {
  const chapters = count - 1;
  if (!place || chapters < 1 || place.index < 1) return 0;
  return Math.min(1, (place.index - 1 + place.progress) / chapters);
}

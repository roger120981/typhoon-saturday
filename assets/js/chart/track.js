// The storm's track as chart time runs: which fix is current, how far the
// ink has gone towards the next one, and how times are written. Pure.

const HOUR = 3_600_000;
const JST_OFFSET = 9 * HOUR;
const DAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];

// The fixes of a storm-track value, in time order, each with its time `t`
// in milliseconds.
export function parseTrack(track) {
  return (track?.fixes ?? [])
    .map((fix) => ({ ...fix, t: Date.parse(fix.time), position: [fix.lng, fix.lat] }))
    .filter((fix) => Number.isFinite(fix.t))
    .sort((a, b) => a.t - b.t);
}

// The track at `time`: the current fix (the last one at or before it), the
// inked path through every fix so far, and its head, interpolated by time
// towards the next fix. `fraction` is how far the head has gone.
export function stateAt(fixes, time) {
  let index = -1;
  for (let i = 0; i < fixes.length && fixes[i].t <= time; i++) index = i;

  if (index === -1) return { index, fix: null, fraction: 0, head: null, path: [] };

  const path = fixes.slice(0, index + 1).map((fix) => fix.position);
  const fix = fixes[index];
  const next = fixes[index + 1];
  let fraction = 0;
  let head = fix.position;

  if (next && time > fix.t) {
    fraction = (time - fix.t) / (next.t - fix.t);
    head = [
      fix.lng + (next.lng - fix.lng) * fraction,
      fix.lat + (next.lat - fix.lat) * fraction,
    ];
    path.push(head);
  }

  return { index, fix, fraction, head, path };
}

// A chapter's progress, 0 to 1, as a time within its `[from, to]` range of
// ISO 8601 times.
export function timeAt(progress, [from, to]) {
  const start = Date.parse(from);
  const end = Date.parse(to);
  const p = Math.min(1, Math.max(0, progress));
  return start + (end - start) * p;
}

// The fixes at 00 UTC, which carry a date stamp on the chart.
export function dateStamps(fixes) {
  return fixes
    .map((fix, index) => ({ fix, index }))
    .filter(({ fix }) => new Date(fix.t).getUTCHours() === 0)
    .map(({ fix, index }) => {
      const date = new Date(fix.t);
      return { index, label: `${date.getUTCDate()} ${MONTHS[date.getUTCMonth()]}` };
    });
}

const pad = (n) => String(n).padStart(2, "0");

// "Mon 7 Oct, 21:00 JST": Japan Standard Time is UTC+9 all year.
export function formatJst(time) {
  const date = new Date(time + JST_OFFSET);
  return (
    `${DAYS[date.getUTCDay()]} ${date.getUTCDate()} ${MONTHS[date.getUTCMonth()]}, ` +
    `${pad(date.getUTCHours())}:${pad(date.getUTCMinutes())} JST`
  );
}

export function formatUtc(time) {
  const date = new Date(time);
  return `${pad(date.getUTCHours())}:${pad(date.getUTCMinutes())} UTC`;
}

const TEN_MINUTES = 600_000;

// The storm's readout at the chart's `time`: that time, to ten minutes,
// in JST and UTC, and the best-track fix its values are from, since the
// values are given only at the fixes.
export function readout(time, fix) {
  const shown = Math.floor(time / TEN_MINUTES) * TEN_MINUTES;
  const fixTime = new Date(fix.t + JST_OFFSET);

  return {
    time: formatJst(shown),
    utc: formatUtc(shown),
    fix: `Values at the ${pad(fixTime.getUTCHours())}:${pad(fixTime.getUTCMinutes())} JST fix`,
  };
}

// Every fix, stamped with its day and time in JST, for the chart close in.
export function fixStamps(fixes) {
  return fixes.map((fix, index) => {
    const date = new Date(fix.t + JST_OFFSET);
    return { index, label: `${DAYS[date.getUTCDay()]} ${pad(date.getUTCHours())}:${pad(date.getUTCMinutes())}` };
  });
}

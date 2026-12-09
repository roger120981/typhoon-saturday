// The narration: one recording per chapter, each in its chapter's
// transcript (`<details data-transcript>`, with the recording's own
// `<audio controls>` for readers without JavaScript).
//
// With JavaScript, the margin's control plays the chapter being read, and
// each chapter's Listen button plays that chapter. While a recording plays,
// its transcript is open, the sentence being spoken is marked in it
// (`timeupdate`), and the margin repeats it as a caption. "Continue into
// next chapter", off by default, goes on to the next chapter at the end of
// each recording.

import { cueIndexAt } from "./cues.js";

function clock(seconds) {
  const total = Math.max(0, Math.floor(seconds));
  return `${Math.floor(total / 60)}:${String(total % 60).padStart(2, "0")}`;
}

export function createNarration({ root, currentChapter, goToChapter }) {
  const toggle = root.querySelector("[data-narration-toggle]");
  const status = root.querySelector("[data-narration-status]");
  const follow = root.querySelector("[data-narration-follow]");
  const caption = root.querySelector("[data-narration-caption]");

  const chapters = [...root.querySelectorAll("[data-transcript]")].map((details, index) => {
    const id = details.dataset.transcript;
    const cues = [...details.querySelectorAll(".cue")].map((node) => ({
      start: Number(node.dataset.start),
      end: Number(node.dataset.end),
      node,
      text: node.textContent.trim(),
    }));

    return {
      id,
      index,
      details,
      cues,
      audio: details.querySelector("audio"),
      listen: root.querySelector(`[data-listen="${CSS.escape(id)}"]`),
      length: cues.length ? cues[cues.length - 1].end : 0,
      cue: -1,
    };
  });

  let active = null;

  const byId = (id) => chapters.find((chapter) => chapter.id === id) ?? null;
  const isPlaying = (chapter) => Boolean(chapter && !chapter.audio.paused && !chapter.audio.ended);

  function say(text) {
    if (caption && caption.textContent !== text) caption.textContent = text;
  }

  function mark(chapter, index) {
    if (index === chapter.cue) return;
    chapter.cues[chapter.cue]?.node.classList.remove("is-current");
    chapter.cue = index;
    const cue = chapter.cues[index];
    cue?.node.classList.add("is-current");
    say(cue ? cue.text : "");
  }

  function render() {
    const playing = isPlaying(active);
    toggle?.setAttribute("aria-pressed", String(playing));

    for (const chapter of chapters) {
      chapter.listen?.setAttribute("aria-pressed", String(chapter === active && playing));
    }

    if (status) {
      status.textContent = active
        ? `Chapter ${active.index + 1} · ${clock(active.audio.currentTime)} / ${clock(active.length || active.audio.duration || 0)}`
        : "";
    }
  }

  function stop(chapter) {
    chapter.audio.pause();
    chapter.audio.currentTime = 0;
    mark(chapter, -1);
  }

  function play(chapter) {
    if (active && active !== chapter) stop(active);
    active = chapter;
    chapter.details.open = true;

    chapter.audio.play().catch(() => {
      if (status) status.textContent = "Narration unavailable";
    });
  }

  function pause(chapter) {
    chapter.audio.pause();
  }

  for (const chapter of chapters) {
    const { audio } = chapter;
    audio.preload = "none";

    audio.addEventListener("play", render);
    audio.addEventListener("pause", render);
    audio.addEventListener("timeupdate", () => {
      if (chapter !== active) return;
      mark(chapter, cueIndexAt(chapter.cues, audio.currentTime));
      render();
    });
    audio.addEventListener("ended", () => {
      mark(chapter, -1);
      const next = chapters[chapter.index + 1];

      if (follow?.checked && next) {
        goToChapter(next.id);
        play(next);
      } else {
        render();
      }
    });

    chapter.listen?.addEventListener("click", () => {
      if (chapter === active && isPlaying(chapter)) pause(chapter);
      else play(chapter);
    });
  }

  toggle?.addEventListener("click", () => {
    if (isPlaying(active)) {
      pause(active);
      return;
    }

    // The chapter being read, else the one paused, else the first.
    const target = byId(currentChapter()) ?? active ?? chapters[0];
    if (target) play(target);
  });

  render();
}

// Tells the story page which chapter the reader is on.
//
// Scrolling stays with the browser and out of Hologram, where every action
// re-renders the page. An IntersectionObserver watches the chapter sections
// and dispatches the page's `enter_chapter` action only when the chapter
// crossing the middle of the viewport changes. The action marks the chapter
// as current and moves the map's camera.

const CHAPTER_SELECTOR = "[data-chapter-id]";

// A band one percent of the viewport high, across its middle: the chapter in
// it is the active one. The chapters are at least a viewport high and leave no
// gap between them (see app.css), so the band is always inside one of them.
const MIDDLE_BAND = "-49% 0px -50% 0px";

export function observeChapters(root = document) {
  const sections = root.querySelectorAll(CHAPTER_SELECTOR);
  const hologram = window.Hologram;

  if (sections.length === 0 || !("IntersectionObserver" in window) || !hologram) {
    return null;
  }

  const reducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)");
  let activeId = null;

  const observer = new IntersectionObserver(
    (entries) => {
      for (const entry of entries) {
        const id = entry.target.dataset.chapterId;

        if (entry.isIntersecting && id !== activeId) {
          activeId = id;

          // Read at dispatch time, so a change of the system setting applies
          // from the next chapter on.
          hologram.dispatchAction("enter_chapter", "page", {
            chapter_id: id,
            reduced_motion: reducedMotion.matches,
          });
        }
      }
    },
    { rootMargin: MIDDLE_BAND },
  );

  sections.forEach((section) => observer.observe(section));

  return observer;
}

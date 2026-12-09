defmodule TyphoonSaturdayWeb.StoryPage do
  @moduledoc """
  The story over one night map: a cover that opens it, seven chapters whose
  text scrolls over the map (the "chart"), an end card and the notices.

  The server renders all of the text, each figure in US customary units with
  its measured original beside it, the transcripts, notices and source
  credits included, so the story reads without JavaScript
  (`TyphoonSaturdayWeb.StoryView` prepares it). The chart itself is marked
  decorative: what it draws is told in the text.

  In the browser, `assets/js` takes over everything that moves: it measures
  where the reader is, draws on the chart, moves its camera to each
  chapter's `data-camera`, switches units and plays the narration. It
  dispatches `:enter_chapter` only when the current chapter changes, and the
  action marks that chapter as current. Scrolling itself never goes through
  an action, since each one renders the page again.
  """

  use Hologram.Page

  alias TyphoonSaturday.Camera
  alias TyphoonSaturday.Content
  alias TyphoonSaturdayWeb.ChartStyle
  alias TyphoonSaturdayWeb.StoryView

  route "/"

  layout TyphoonSaturdayWeb.MainLayout

  def init(_params, component, _server) do
    story = Content.story()
    view = StoryView.build(story)

    put_state(component,
      page_title: story.title,
      story: view,
      map_style: ChartStyle.style(),
      map_view: Camera.view(StoryView.cover_camera()),
      active_chapter_id: nil
    )
  end

  def template do
    ~HOLO"""
    <a class="skip-link" href="#story">Skip to the story</a>
    <div class="chart" aria-hidden="true" inert="inert">
      <div class="chart__window">
        <HoloMap.Map
          cid="story-map"
          class="chart__map"
          style={@map_style}
          center={@map_view.center}
          zoom={@map_view.zoom}
          pitch={@map_view.pitch}
          bearing={@map_view.bearing}
          interactive={false}
          attribution_control={false}
          height={nil}
        />
        <svg class="chart__sheet" data-chart-sheet="sheet" xmlns="http://www.w3.org/2000/svg"></svg>
        <div class="chart__notes" data-chart-notes="notes"></div>
      </div>
    </div>
    <header class="chrome">
      <a class="chrome__home" href="https://stories.cruzdigitals.com"><svg class="chrome__back" viewBox="0 0 16 16" aria-hidden="true" focusable="false"><path d="M9.5 3.5 5 8l4.5 4.5" /></svg>Stories</a>
      <p class="chrome__title">Typhoon Hagibis <span class="chrome__dates">4–13 October 2019</span></p>
      <div class="chrome__controls">
        <fieldset class="units" data-units-switch="units">
          <legend class="units__legend">Units</legend>
          <label class="units__option"><input class="units__input" type="radio" name="units" value="us" /><span>US</span></label>
          <label class="units__option"><input class="units__input" type="radio" name="units" value="metric" /><span>Metric</span></label>
        </fieldset>
        <div class="narration" data-narration="narration">
          <button class="narration__toggle" type="button" data-narration-toggle="toggle" aria-pressed="false">
            <svg class="icon icon--play" viewBox="0 0 16 16" aria-hidden="true" focusable="false"><path d="M4.5 2.5 13 8l-8.5 5.5z" /></svg>
            <svg class="icon icon--pause" viewBox="0 0 16 16" aria-hidden="true" focusable="false"><path d="M4.5 3v10M11.5 3v10" /></svg>
            <span class="narration__label" data-narration-label="label">Listen</span>
          </button>
          <label class="narration__follow"><input class="narration__check" type="checkbox" data-narration-follow="follow" aria-describedby="narration-follow-description" /><span>Continue <span class="narration__more">into next chapter</span></span></label>
          <span id="narration-follow-description" class="visually-hidden">When a chapter's narration ends, the next chapter's plays and the page scrolls to it.</span>
          <span class="narration__status" data-narration-status="status"></span>
        </div>
      </div>
      <nav class="chapter-index" aria-label="Chapters">
        <span class="chapter-index__fill" data-rail-fill="fill" aria-hidden="true"></span>
        <ol class="chapter-index__list">
          {%for chapter <- @story.chapters}
            <li class="chapter-index__item"><a class="chapter-index__link" href={"#" <> chapter.id}><span class="chapter-index__label">{chapter.title}</span></a></li>
          {/for}
        </ol>
      </nav>
    </header>
    <div class="chart-margin" aria-hidden="true"><p class="chart-credit">© OpenFreeMap © OpenMapTiles © OpenStreetMap contributors</p></div>
    <aside class="dayscale" aria-label="The race weekend at Suzuka, Thursday 10 to Sunday 13 October 2019">
      <ol class="dayscale__days">
        {%for day <- @story.days}
          {%if day.struck}
            <li class="dayscale__day dayscale__day--struck" data-day={day.date}><s class="dayscale__label">{day.label}</s><span class="visually-hidden"> (cancelled)</span><span class="dayscale__note" aria-hidden="true">cancelled</span></li>
          {%else}
            <li class="dayscale__day" data-day={day.date}><span class="dayscale__label">{day.label}</span></li>
          {/if}
        {/for}
      </ol>
      <svg class="dayscale__rule" viewBox="0 0 96 12" preserveAspectRatio="none" aria-hidden="true" focusable="false">
        <path class="dayscale__base" d="M0 2H48M72 2H96" />
        <path class="dayscale__ticks" d="M0 2V12M24 2V12M48 2V12M72 2V12M96 2V12" />
      </svg>
      <span class="dayscale__cursor" data-dayscale-cursor="cursor" aria-hidden="true"></span>
      <p class="caption" data-narration-caption="caption" aria-hidden="true"></p>
    </aside>
    <main id="story" class="story" data-active-chapter={@active_chapter_id}>
      <section class="cover" data-section="cover" data-camera={@story.cover.camera} aria-labelledby="story-title">
        <div class="cover__first">
          <div class="cover__title">
            <p class="cover__facts"><span>Typhoon Hagibis</span><span>Suzuka, Japan</span><span>October 2019</span></p>
            <h1 id="story-title" class="cover__heading">{@story.cover.title}</h1>
            <p class="cover__dek">{@story.cover.dek}</p>
          </div>
          <p class="cover__strip" aria-hidden="true"><span class="strip__item"><svg viewBox="0 0 24 12" focusable="false"><path class="key-track" d="M1 10 12 6l11-4" /><circle class="key-fix" cx="12" cy="6" r="1.75" /></svg>Track</span><span class="strip__item"><svg viewBox="0 0 24 12" focusable="false"><path class="key-ring" d="M4 6a8 4.5 0 1 0 16 0a8 4.5 0 1 0-16 0" /></svg>Wind rings</span><span class="strip__item"><svg viewBox="0 0 24 12" focusable="false"><rect class="key-jma" x="8.5" y="2.5" width="7" height="7" /></svg>JMA</span><span class="strip__item"><svg viewBox="0 0 24 12" focusable="false"><path class="key-cross" d="M12 1.5v9M7.5 6h9" /></svg>Suzuka</span></p>
          <p class="cover__cue" aria-hidden="true">Scroll to read</p>
        </div>
        <div class="legend">
          <h2 class="legend__title">Legend</h2>
          <dl class="legend__items">
            <div class="legend__item">
              <dt class="legend__key"><svg viewBox="0 0 40 16" aria-hidden="true" focusable="false"><path class="key-track" d="M2 12 14 9l12-3 12-3" /><circle class="key-fix" cx="14" cy="9" r="2" /><circle class="key-fix" cx="26" cy="6" r="2" /></svg><span class="visually-hidden">Ink line with dots</span></dt>
              <dd class="legend__text">Track: JTWC best track, a fix every 6 hours</dd>
            </div>
            <div class="legend__item">
              <dt class="legend__key"><svg viewBox="0 0 40 16" aria-hidden="true" focusable="false"><path class="key-ring" d="M8 8a12 6.5 0 1 0 24 0a12 6.5 0 1 0-24 0" /><path class="key-ring" d="M14 8a6 3.5 0 1 0 12 0a6 3.5 0 1 0-12 0" /></svg><span class="visually-hidden">Closed rings</span></dt>
              <dd class="legend__text">Wind rings, 34, 50 and 64 kt: JTWC, 1-minute sustained winds</dd>
            </div>
            <div class="legend__item">
              <dt class="legend__key"><svg viewBox="0 0 40 16" aria-hidden="true" focusable="false"><rect class="key-jma" x="16" y="4" width="8" height="8" /></svg><span class="visually-hidden">Open square</span></dt>
              <dd class="legend__text">Milestones: JMA best track, 10-minute sustained winds</dd>
            </div>
            <div class="legend__item">
              <dt class="legend__key"><svg viewBox="0 0 40 16" aria-hidden="true" focusable="false"><path class="key-cross" d="M20 3v10M15 8h10" /></svg><span class="visually-hidden">Cross</span></dt>
              <dd class="legend__text">Suzuka Circuit</dd>
            </div>
          </dl>
          {%if @story.rings_note}
            <p class="legend__note" data-rings-note="note">{%for s <- @story.rings_note}{%if s.kind == :text}{s.text}{%else}<data class="fig" value={s.value} data-unit={s.unit}><span class="fig__us">{s.us}</span><span class="fig__paren"> (</span><span class="fig__orig">{s.original}</span><span class="fig__paren">)</span></data>{/if}{/for}</p>
          {/if}
          <p class="legend__sources">Times in JST (UTC+9). Data: JTWC, JMA, OpenStreetMap. Map: OpenFreeMap.</p>
        </div>
        <div class="cover__notes">
          {%if @story.cover.byline}
            <p class="cover__byline">{@story.cover.byline}</p>
          {/if}
          {%if @story.cover.notice}
            <p class="cover__notice">{%for s <- @story.cover.notice}{%if s.kind == :text}{s.text}{%else}<data class="fig" value={s.value} data-unit={s.unit}><span class="fig__us">{s.us}</span><span class="fig__paren"> (</span><span class="fig__orig">{s.original}</span><span class="fig__paren">)</span></data>{/if}{/for}</p>
          {/if}
        </div>
      </section>
      {%for chapter <- @story.chapters}
        <section id={chapter.id} class="chapter" style={chapter.style} data-section={chapter.id} data-chapter-id={chapter.id} data-camera={chapter.camera} aria-labelledby={chapter.heading_id} aria-current={if chapter.id == @active_chapter_id do "step" end}>
          <div class="note note--lead">
            <p class="chapter__kicker">{chapter.kicker}</p>
            <h2 id={chapter.heading_id} class="chapter__title">{chapter.title}</h2>
            {%if chapter.narration}
              <button class="listen" type="button" data-listen={chapter.id}><svg class="icon icon--play" viewBox="0 0 16 16" aria-hidden="true" focusable="false"><path d="M4.5 2.5 13 8l-8.5 5.5z" /></svg><svg class="icon icon--pause" viewBox="0 0 16 16" aria-hidden="true" focusable="false"><path d="M4.5 3v10M11.5 3v10" /></svg><span class="listen__label">Listen</span><span class="listen__length">{chapter.narration.length}</span></button>
            {/if}
            {%for segments <- chapter.lead}
              <p class="copy">{%for s <- segments}{%if s.kind == :text}{s.text}{%else}<data class="fig" value={s.value} data-unit={s.unit}><span class="fig__us">{s.us}</span><span class="fig__paren"> (</span><span class="fig__orig">{s.original}</span><span class="fig__paren">)</span></data>{/if}{/for}</p>
            {/for}
          </div>
          {%for block <- chapter.blocks}
            {%if block.kind == :note}
              <div class="note" data-mark={block.mark}>
                <p class="copy">{%for s <- block.segments}{%if s.kind == :text}{s.text}{%else}<data class="fig" value={s.value} data-unit={s.unit}><span class="fig__us">{s.us}</span><span class="fig__paren"> (</span><span class="fig__orig">{s.original}</span><span class="fig__paren">)</span></data>{/if}{/for}</p>
              </div>
            {/if}
            {%if block.kind == :stage}
              <div class="stage" data-stage={block.id} data-from={block.from} data-to={block.to}>
                <div class="stage__run" aria-hidden="true"></div>
                <div class="note note--records" data-stage-note="note">
                  {%for record <- block.records}
                    <figure class={"record record--" <> record.id} data-record={record.id} data-planned={record[:planned]}>
                      <figcaption class="record__caption">
                        <p class="record__title">{%for s <- record.title}{%if s.kind == :text}{s.text}{%else}<data class="fig" value={s.value} data-unit={s.unit}><span class="fig__us">{s.us}</span><span class="fig__paren"> (</span><span class="fig__orig">{s.original}</span><span class="fig__paren">)</span></data>{/if}{/for}</p>
                        {%if record.notice}
                          <p class="record__notice">{record.notice}</p>
                        {/if}
                        <p class="record__alt">{%for s <- record.summary}{%if s.kind == :text}{s.text}{%else}<data class="fig" value={s.value} data-unit={s.unit}><span class="fig__us">{s.us}</span><span class="fig__paren"> (</span><span class="fig__orig">{s.original}</span><span class="fig__paren">)</span></data>{/if}{/for}</p>
                      </figcaption>
                      <svg class="record__plot" aria-hidden="true" focusable="false"></svg>
                      {%if record[:lap_time]}
                        <div class="record__controls">
                          <button class="play" type="button" data-lap-play="play" aria-pressed="false"><svg class="icon icon--play" viewBox="0 0 16 16" aria-hidden="true" focusable="false"><path d="M4.5 2.5 13 8l-8.5 5.5z" /></svg><svg class="icon icon--pause" viewBox="0 0 16 16" aria-hidden="true" focusable="false"><path d="M4.5 3v10M11.5 3v10" /></svg><span>Play lap</span></button>
                          <p class="record__clock"><span class="record__elapsed" data-lap-clock="clock">0:00.000</span><span class="record__of"> of </span>{record.lap_time}</p>
                        </div>
                      {/if}
                      <p class="record__source">{record.source}</p>
                      {%if record.table}
                        <table class="visually-hidden">
                          <tr><th scope="col">Time (JST)</th><th scope="col">Level</th></tr>
                          {%for row <- record.table}
                            <tr><td>{row.time}</td><td>{%for s <- row.level}{%if s.kind == :text}{s.text}{%else}<data class="fig" value={s.value} data-unit={s.unit}><span class="fig__us">{s.us}</span><span class="fig__paren"> (</span><span class="fig__orig">{s.original}</span><span class="fig__paren">)</span></data>{/if}{/for}</td></tr>
                          {/for}
                        </table>
                      {/if}
                    </figure>
                  {/for}
                </div>
              </div>
            {/if}
            {%if block.kind == :timeline}
              <figure class="note timeline" data-timeline={block.id} data-first={block.first} data-last={block.last}>
                <figcaption class="record__caption">
                  <p class="record__title">{%for s <- block.title}{%if s.kind == :text}{s.text}{%else}<data class="fig" value={s.value} data-unit={s.unit}><span class="fig__us">{s.us}</span><span class="fig__paren"> (</span><span class="fig__orig">{s.original}</span><span class="fig__paren">)</span></data>{/if}{/for}</p>
                  <p class="timeline__key"><span class="rating" style="--rating: 0" aria-hidden="true"><span class="rating__value"></span></span><span class="timeline__key-text">{block.key}</span></p>
                </figcaption>
                <div class="timeline__body">
                  <svg class="timeline__axis" aria-hidden="true" focusable="false"></svg>
                  <ol class="timeline__events">
                    {%for event <- block.events}
                      <li class={"event event--" <> event.precision <> if(event.circa, do: " event--circa", else: "")} data-precision={event.precision} data-from={event.from} data-to={event.to}>
                        <time class="event__date" datetime={event.datetime}>{event.date}</time>
                        {%if event.check}
                          <span class="event__check">{event.check}</span>
                        {/if}
                        <span class="event__title">{event.title}</span>
                        <span class="event__text">{event.text}</span>
                        {%if event.rating}
                          <span class="event__rating"><span class="rating" style={event.rating_style} aria-hidden="true"><span class="rating__value"></span></span><span class="rating__number" aria-hidden="true">{event.rating}</span><span class="visually-hidden">{event.rating_text}</span></span>
                        {/if}
                      </li>
                    {/for}
                  </ol>
                </div>
                <p class="timeline__scale">Disruption ratings:{%for step <- block.scale} <span class="timeline__step"><b>{step.value}</b> {step.meaning}</span>{/for}</p>
                <p class="record__source">{block.source}</p>
              </figure>
            {/if}
          {/for}
          {%if chapter.narration}
            <details class="note transcript" data-transcript={chapter.id}>
              <summary class="transcript__summary">Narration transcript <span class="transcript__length">{chapter.narration.length}, synthetic voice</span></summary>
              <audio class="transcript__audio" controls="controls" preload="none" src={chapter.narration.media_url} data-audio={chapter.id}></audio>
              <p class="transcript__text">{%for cue <- chapter.narration.cues}<span class="cue" data-start={cue.start} data-end={cue.end}>{cue.text}</span>{/for}</p>
            </details>
          {/if}
        </section>
      {/for}
    </main>
    <section class="end-card" aria-labelledby="end-title">
      <p class="end-card__facts"><span>Typhoon Hagibis</span><span>Suzuka, Japan</span><span>October 2019</span></p>
      <h2 id="end-title" class="end-card__title">{@story.cover.title}</h2>
      <p class="end-card__actions">
        <a class="end-card__action end-card__action--primary" href="#story-title"><span aria-hidden="true">↑</span> Back to the start</a>
        <a class="end-card__action" href="#colophon-title">Notices and sources <span aria-hidden="true">↓</span></a>
      </p>
      <p class="end-card__more"><span class="end-card__label">More interactive stories</span> <a class="end-card__stories" href="https://stories.cruzdigitals.com">Stories</a></p>
    </section>
    <footer class="colophon" aria-labelledby="colophon-title">
      <h2 id="colophon-title" class="colophon__title">Notices and sources</h2>
      <div class="colophon__grid">
        <section class="colophon__part" aria-labelledby="colophon-notices">
          <h3 id="colophon-notices" class="colophon__heading">Notices</h3>
          <ul class="colophon__list">
            {%for notice <- @story.notices}
              <li>{%for s <- notice}{%if s.kind == :text}{s.text}{%else}<data class="fig" value={s.value} data-unit={s.unit}><span class="fig__us">{s.us}</span><span class="fig__paren"> (</span><span class="fig__orig">{s.original}</span><span class="fig__paren">)</span></data>{/if}{/for}</li>
            {/for}
          </ul>
        </section>
        <section class="colophon__part colophon__part--sources" aria-labelledby="colophon-sources">
          <h3 id="colophon-sources" class="colophon__heading">Sources</h3>
          <ul class="colophon__list">
            {%for credit <- @story.credits}
              <li>
                {%if credit.url}
                  <a href={credit.url} rel="noopener">{credit.credit}</a>
                {%else}
                  {credit.credit}
                {/if}
                {%if credit.licence}
                  <span class="colophon__licence">{credit.licence}</span>
                {/if}
              </li>
            {/for}
          </ul>
        </section>
        <section class="colophon__part" aria-labelledby="colophon-chart">
          <h3 id="colophon-chart" class="colophon__heading">The chart</h3>
          <p>Basemap: <a href="https://openfreemap.org" rel="noopener">OpenFreeMap</a>, © <a href="https://www.openmaptiles.org/" rel="noopener">OpenMapTiles</a>, data from <a href="https://www.openstreetmap.org/copyright" rel="noopener">OpenStreetMap</a> contributors.</p>
          <p>Figures are given as measured, in metric units, with US customary equivalents rounded to the precision of the measurement. Times are Japan Standard Time.</p>
          <p>Type: Fraunces by the Fraunces Project Authors, Instrument Sans by the Instrument Sans Project Authors and IBM Plex Mono by IBM, all under the <a href="/fonts/FONTLOG.txt">SIL Open Font License 1.1</a>.</p>
        </section>
      </div>
    </footer>
    """
  end

  def action(:enter_chapter, %{chapter_id: chapter_id}, component) do
    known? = Enum.any?(component.state.story.chapters, &(&1.id == chapter_id))

    if known? and chapter_id != component.state.active_chapter_id do
      put_state(component, :active_chapter_id, chapter_id)
    else
      component
    end
  end
end

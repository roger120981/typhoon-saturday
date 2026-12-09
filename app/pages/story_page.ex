defmodule TyphoonSaturdayWeb.StoryPage do
  @moduledoc """
  The story as one printed weather chart: a cover and seven chapters whose
  text scrolls over a single sticky chart.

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
        >
          <HoloMap.Control.Attribution compact={false} position="bottom-right" />
        </HoloMap.Map>
        <svg class="chart__sheet" data-chart-sheet="sheet" xmlns="http://www.w3.org/2000/svg"></svg>
        <div class="chart__notes" data-chart-notes="notes"></div>
      </div>
      <div class="chart__margin" data-chart-margin="margin"></div>
    </div>
    <header class="chrome">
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
          <span class="narration__status" data-narration-status="status"></span>
          <label class="narration__follow"><input class="narration__check" type="checkbox" data-narration-follow="follow" /><span>Follow chapters</span></label>
        </div>
      </div>
    </header>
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
        <path class="dayscale__ticks" d="M0 2V12M24 2V12M48 2V12M72 2V12M96 2V12M6 2V6M12 2V7.5M18 2V6M30 2V6M36 2V7.5M42 2V6M78 2V6M84 2V7.5M90 2V6" />
        <path class="dayscale__strike" d="M48.5 7H71.5" pathLength="1" />
      </svg>
      <span class="dayscale__cursor" data-dayscale-cursor="cursor" aria-hidden="true"></span>
      <p class="caption" data-narration-caption="caption" aria-hidden="true"></p>
    </aside>
    <main id="story" class="story" data-active-chapter={@active_chapter_id}>
      <section class="cover" data-section="cover" data-camera={@story.cover.camera} aria-labelledby="story-title">
        <div class="cover__title">
          <h1 id="story-title" class="cover__heading">{@story.cover.title}</h1>
          <p class="cover__dek">{@story.cover.dek}</p>
        </div>
        <div class="cover__margin">
          <div class="cover__notes">
            {%if @story.cover.byline}
              <p class="cover__byline">{@story.cover.byline}</p>
            {/if}
            {%if @story.cover.notice}
              <p class="cover__notice">{%for s <- @story.cover.notice}{%if s.kind == :text}{s.text}{%else}<data class="fig" value={s.value} data-unit={s.unit}><span class="fig__us">{s.us}</span><span class="fig__paren"> (</span><span class="fig__orig">{s.original}</span><span class="fig__paren">)</span></data>{/if}{/for}</p>
            {/if}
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
            <p class="legend__sources">Times in JST (UTC+9). Data: JTWC, JMA, OpenStreetMap. Map: OpenFreeMap.</p>
          </div>
        </div>
      </section>
      {%for chapter <- @story.chapters}
        <section id={chapter.id} class="chapter" data-section={chapter.id} data-chapter-id={chapter.id} data-camera={chapter.camera} style={chapter.style} aria-labelledby={chapter.heading_id} aria-current={if chapter.id == @active_chapter_id do "step" end}>
          <div class="note note--lead">
            <h2 id={chapter.heading_id} class="chapter__title">{chapter.title}</h2>
            {%if chapter.narration}
              <button class="listen" type="button" data-listen={chapter.id}><svg class="icon icon--play" viewBox="0 0 16 16" aria-hidden="true" focusable="false"><path d="M4.5 2.5 13 8l-8.5 5.5z" /></svg><svg class="icon icon--pause" viewBox="0 0 16 16" aria-hidden="true" focusable="false"><path d="M4.5 3v10M11.5 3v10" /></svg><span class="listen__label">Listen</span><span class="listen__length">{chapter.narration.length}</span></button>
            {/if}
            {%for segments <- chapter.lead}
              <p class="copy">{%for s <- segments}{%if s.kind == :text}{s.text}{%else}<data class="fig" value={s.value} data-unit={s.unit}><span class="fig__us">{s.us}</span><span class="fig__paren"> (</span><span class="fig__orig">{s.original}</span><span class="fig__paren">)</span></data>{/if}{/for}</p>
            {/for}
          </div>
          {%for segments <- chapter.rest}
            <div class="note">
              <p class="copy">{%for s <- segments}{%if s.kind == :text}{s.text}{%else}<data class="fig" value={s.value} data-unit={s.unit}><span class="fig__us">{s.us}</span><span class="fig__paren"> (</span><span class="fig__orig">{s.original}</span><span class="fig__paren">)</span></data>{/if}{/for}</p>
            </div>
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
          <p>Lettering: Routed Gothic by Darren Embry and Literata by TypeTogether, both under the <a href="/fonts/FONTLOG.txt">SIL Open Font License 1.1</a>.</p>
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

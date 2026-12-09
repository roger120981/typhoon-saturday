defmodule TyphoonSaturdayWeb.StoryPage do
  @moduledoc """
  The story: a header and its chapters, scrolling over one sticky map.

  The server renders all of the text, notices and source credits included,
  so the story reads without JavaScript. The datasets the map draws are not
  part of the page: they are fetched from `/data/<key>.json`.
  In the browser, `assets/js/story_scroll.js` watches the chapters and
  dispatches `:enter_chapter` only when the active chapter changes; the action
  marks the chapter as current and moves the map's camera to it. Scrolling
  itself never goes through an action, since each one re-renders the page.
  """

  use Hologram.Page

  alias TyphoonSaturday.Camera
  alias TyphoonSaturday.Content

  route "/"

  layout TyphoonSaturdayWeb.MainLayout

  # The map's cid, also written in the template, where module attributes are
  # not in scope.
  @map_cid "story-map"

  # OpenFreeMap's dark basemap needs no key.
  @map_style "https://tiles.openfreemap.org/styles/dark"

  def init(_params, component, _server) do
    story = Content.story()
    [first_chapter | _chapters] = story.chapters

    put_state(component,
      page_title: story.title,
      story: story,
      map_style: @map_style,
      view: Camera.view(first_chapter.camera),
      active_chapter_id: nil,
      accent: first_chapter.accent
    )
  end

  def template do
    ~HOLO"""
    <main class="story" data-active-chapter={@active_chapter_id} style="--accent: {@accent}">
      <div class="story-map">
        <HoloMap.Map
          cid="story-map"
          class="story-map__canvas"
          style={@map_style}
          center={@view.center}
          zoom={@view.zoom}
          pitch={@view.pitch}
          bearing={@view.bearing}
          interactive={false}
          height="100%"
        />
      </div>
      <article class="story-text">
        <header class="story-header">
          <h1>{@story.title}</h1>
          <p class="story-dek">{@story.dek}</p>
          {%if @story.byline}
            <p class="story-byline">{@story.byline}</p>
          {/if}
        </header>
        {%for chapter <- @story.chapters}
          <section
            id={chapter.id}
            class="chapter"
            data-chapter-id={chapter.id}
            aria-current={if chapter.id == @active_chapter_id do "step" end}
          >
            <div class="chapter__card">
              <h2>{chapter.title}</h2>
              {%for paragraph <- chapter.paragraphs}
                <p>{paragraph}</p>
              {/for}
            </div>
          </section>
        {/for}
        <footer class="story-footer">
          <ul class="story-notices">
            {%for notice <- @story.notices}
              <li>{notice}</li>
            {/for}
          </ul>
          <h2>Sources</h2>
          <ul class="story-credits">
            {%for credit <- @story.credits}
              <li>
                {%if credit.url}
                  <a href={credit.url} rel="noopener">{credit.credit}</a>
                {%else}
                  {credit.credit}
                {/if}
                {%if credit.licence}
                  <span class="story-credits__licence">{credit.licence}</span>
                {/if}
              </li>
            {/for}
          </ul>
        </footer>
      </article>
    </main>
    """
  end

  def action(:enter_chapter, %{chapter_id: chapter_id} = params, component) do
    chapter = Enum.find(component.state.story.chapters, &(&1.id == chapter_id))

    if chapter && chapter_id != component.state.active_chapter_id do
      move_camera(chapter.camera, params[:reduced_motion] == true)
      put_state(component, active_chapter_id: chapter_id, accent: chapter.accent)
    else
      component
    end
  end

  defp move_camera(camera, reduced_motion?) do
    case Camera.move(camera, reduced_motion?) do
      {:fly_to, opts} -> HoloMap.API.fly_to(@map_cid, opts)
      {:ease_to, opts} -> HoloMap.API.ease_to(@map_cid, opts)
      {:jump_to, opts} -> HoloMap.API.jump_to(@map_cid, opts)
    end
  end
end

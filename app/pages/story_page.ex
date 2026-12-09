defmodule TyphoonSaturdayWeb.StoryPage do
  @moduledoc """
  The story: a header and its chapters, scrolling over one sticky map.

  The server renders all of the text, so the story reads without JavaScript.
  """

  use Hologram.Page

  alias TyphoonSaturday.Camera
  alias TyphoonSaturday.Content

  route "/"

  layout TyphoonSaturdayWeb.MainLayout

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
              <p>{chapter.body}</p>
            </div>
          </section>
        {/for}
      </article>
    </main>
    """
  end
end

defmodule TyphoonSaturdayWeb.StoryPageTest do
  use TyphoonSaturdayWeb.ConnCase, async: true

  alias TyphoonSaturday.Content

  setup %{conn: conn} do
    %{html: conn |> get("/") |> html_response(200), story: Content.story()}
  end

  test "server-renders the story's title, dek and byline", %{html: html, story: story} do
    assert html =~ ~r{<h1[^>]*>\s*#{Regex.escape(escape(story.title))}\s*</h1>}
    assert html =~ escape(story.dek)
    assert html =~ escape(story.byline)
  end

  test "server-renders all seven chapters in order, paragraph by paragraph",
       %{html: html, story: story} do
    rendered_titles =
      ~r{<section[^>]*data-chapter-id="[^"]+"[^>]*>.*?<h2[^>]*>\s*([^<]+?)\s*</h2>}s
      |> Regex.scan(html, capture: :all_but_first)
      |> List.flatten()

    assert rendered_titles == Enum.map(story.chapters, &escape(&1.title))

    for chapter <- story.chapters, paragraph <- chapter.paragraphs do
      assert html =~ ~r{<p[^>]*>\s*#{Regex.escape(escape(paragraph))}\s*</p>}
    end
  end

  test "renders the real copy, with its exact figures", %{html: html} do
    assert html =~
             "91 dead and 3 missing (Fire and Disaster Management Agency figures as of 10 April 2020)"

    assert html =~ "illustrative reconstruction, not official telemetry"
    refute html =~ "Placeholder"
  end

  test "shows the notices and credits the story's sources require", %{html: html, story: story} do
    for notice <- story.notices, do: assert(html =~ escape(notice))

    for credit <- story.credits do
      assert html =~ escape(credit.credit)
      if credit.url, do: assert(html =~ ~s(href="#{escape(credit.url)}"))
    end
  end

  test "renders the map container and loads MapLibre's stylesheet", %{html: html} do
    assert html =~ ~s(id="hm--story-map")
    assert html =~ ~s(href="/assets/maplibre-gl.css")
  end

  test "starts with no active chapter", %{html: html} do
    refute html =~ "aria-current"
  end

  test "stays light: the datasets are fetched separately, not inlined", %{html: html} do
    assert byte_size(html) < 150_000
    refute html =~ "suzuka_lap_trace\":{"
    refute html =~ ~r/cms_[0-9a-f]{8}/
  end

  defp escape(text), do: Plug.HTML.html_escape(text)
end

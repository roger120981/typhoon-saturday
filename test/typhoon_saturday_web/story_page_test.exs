defmodule TyphoonSaturdayWeb.StoryPageTest do
  use TyphoonSaturdayWeb.ConnCase, async: true

  alias TyphoonSaturday.Content.Fixture

  setup %{conn: conn} do
    %{html: conn |> get("/") |> html_response(200), story: Fixture.story()}
  end

  test "server-renders the story's title and dek", %{html: html, story: story} do
    assert html =~ ~r{<h1[^>]*>\s*#{Regex.escape(escape(story.title))}\s*</h1>}
    assert html =~ escape(story.dek)
  end

  test "server-renders all seven chapters in order", %{html: html, story: story} do
    rendered_titles =
      ~r{<section[^>]*data-chapter-id="[^"]+"[^>]*>.*?<h2[^>]*>\s*([^<]+?)\s*</h2>}s
      |> Regex.scan(html, capture: :all_but_first)
      |> List.flatten()

    assert rendered_titles == Enum.map(story.chapters, &escape(&1.title))

    for chapter <- story.chapters do
      assert html =~ escape(chapter.body)
    end
  end

  test "renders the map container and loads MapLibre's stylesheet", %{html: html} do
    assert html =~ ~s(id="hm--story-map")
    assert html =~ ~s(href="/assets/maplibre-gl.css")
  end

  test "starts with no active chapter", %{html: html} do
    refute html =~ "aria-current"
  end

  defp escape(text), do: Plug.HTML.html_escape(text)
end

defmodule TyphoonSaturdayWeb.StoryPageTest do
  use TyphoonSaturdayWeb.ConnCase, async: true

  alias TyphoonSaturday.Content

  setup %{conn: conn} do
    %{html: conn |> get("/") |> html_response(200), story: Content.story()}
  end

  describe "the cover, the first viewport" do
    test "sets the title, dek and byline", %{html: html, story: story} do
      cover = section(html, ~s(class="cover"))

      assert cover =~ ~r{<h1[^>]*>\s*#{Regex.escape(escape(story.title))}\s*</h1>}
      assert cover =~ escape(story.dek)
      assert cover =~ "Cruz Digitals"
      assert story.byline == "Cruz Digitals"
    end

    test "carries the unofficial notice as a margin note", %{html: html} do
      assert section(html, ~s(class="cover")) =~
               "Unofficial. This is an independent editorial project. It is not associated in any way with the Formula 1 companies"
    end

    test "has a legend naming each agency and its averaging period", %{html: html} do
      legend = section(html, ~s(class="legend"))

      assert legend =~ "JTWC"
      assert legend =~ "1-minute sustained winds"
      assert legend =~ "JMA"
      assert legend =~ "10-minute sustained winds"
      assert legend =~ "34, 50 and 64"
      assert legend =~ "OpenStreetMap"
    end
  end

  describe "the chart's margin" do
    test "rules the race weekend, Thu 10 to Sun 13 Oct, Saturday struck", %{html: html} do
      scale = section(html, ~s(class="dayscale"))

      for day <- ["Thu 10", "Fri 11", "Sun 13"], do: assert(scale =~ day)
      assert scale =~ ~r{<s[^>]*>\s*Sat 12\s*</s>}
      assert scale =~ "cancelled"
      assert scale =~ ~s(dayscale__day--struck)
    end

    test "offers the units switch, US customary or metric", %{html: html} do
      assert html =~ ~r{<input[^>]*type="radio"[^>]*name="units"[^>]*value="us"}
      assert html =~ ~r{<input[^>]*type="radio"[^>]*name="units"[^>]*value="metric"}
      assert html =~ ">US</"
      assert html =~ ">Metric</"
    end

    test "offers the narration control", %{html: html} do
      assert html =~ ~r{<button[^>]*data-narration-toggle}
      assert html =~ "Listen"
      assert html =~ ~r{<input[^>]*type="checkbox"[^>]*data-narration-follow}
    end
  end

  test "server-renders all seven chapters in order, every paragraph", %{html: html, story: story} do
    rendered_titles =
      ~r{<section[^>]*data-chapter-id="[^"]+"[^>]*>.*?<h2[^>]*>\s*([^<]+?)\s*</h2>}s
      |> Regex.scan(html, capture: :all_but_first)
      |> List.flatten()

    assert rendered_titles == Enum.map(story.chapters, &escape(&1.title))

    paragraphs = Enum.map(Regex.scan(~r{<p class="copy"[^>]*>(.*?)</p>}s, html), &metric_text/1)

    for chapter <- story.chapters, paragraph <- chapter.paragraphs do
      assert escape(paragraph) in paragraphs
    end
  end

  test "shows each figure in US units with its measured original", %{html: html} do
    assert html =~
             ~s|<data class="fig" value="922.5" data-unit="mm"><span class="fig__us">36.3\u00a0in</span><span class="fig__paren"> (</span><span class="fig__orig">922.5\u00a0mm</span><span class="fig__paren">)</span></data>|

    assert html =~ ~s(<data class="fig" value="190" data-unit="km">)
    assert html =~ "120 mi"
  end

  test "renders the real copy, with its exact figures", %{html: html} do
    assert html =~
             "91 dead and 3 missing (Fire and Disaster Management Agency figures as of 10 April 2020)"

    assert html =~ "illustrative reconstruction, not official telemetry"
    refute html =~ "Placeholder"
  end

  test "gives each chapter its narration transcript, readable as text", %{
    html: html,
    story: story
  } do
    for chapter <- story.chapters do
      transcript = section(html, ~s(data-transcript="#{chapter.id}"))

      assert transcript =~ ~s(src="#{chapter.narration.media_url}")
      cue = hd(chapter.narration.cues)
      assert transcript =~ ~s(data-start="#{cue.start}")
      assert transcript =~ escape(cue.text)
    end

    assert html =~ "synthetic voice"
  end

  test "hands each chapter's camera to the browser", %{html: html, story: story} do
    for chapter <- story.chapters do
      assert [_, json] =
               Regex.run(~r{data-chapter-id="#{chapter.id}"[^>]*data-camera="([^"]+)"}, html)

      assert json |> unescape() |> Jason.decode!() == chapter.camera
    end
  end

  test "shows the notices and credits the story's sources require", %{html: html, story: story} do
    colophon = metric_text(["", section(html, ~s(class="colophon"))])

    for notice <- story.notices, do: assert(colophon =~ escape(notice))

    for credit <- story.credits do
      assert html =~ escape(credit.credit)
      if credit.url, do: assert(html =~ ~s(href="#{escape(credit.url)}"))
    end

    assert colophon =~ "OpenFreeMap"
    assert colophon =~ "Routed Gothic"
    assert colophon =~ "Literata"
  end

  test "is one English document with landmarks and a skip link", %{html: html} do
    assert html =~ ~s(<html lang="en")
    assert html =~ ~r{<a[^>]*class="skip-link"[^>]*href="#story"}
    assert html =~ ~r{<main[^>]*id="story"}
    assert html =~ ~r{<header[^>]*class="chrome"}
    assert html =~ ~r{<footer[^>]*class="colophon"}
  end

  test "keeps the chart out of the accessibility tree", %{html: html} do
    assert html =~ ~r{<div[^>]*class="chart"[^>]*aria-hidden="true"}
    assert html =~ ~s(id="hm--story-map")
  end

  test "loads MapLibre's stylesheet and preloads the two faces", %{html: html} do
    assert html =~ ~s(href="/assets/maplibre-gl.css")

    for font <- ~w(routed-gothic literata) do
      assert html =~
               ~r{<link[^>]*rel="preload"[^>]*href="/fonts/#{font}.woff2"[^>]*as="font"[^>]*crossorigin}
    end
  end

  test "starts with no active chapter", %{html: html} do
    refute html =~ "aria-current"
  end

  test "stays light: the datasets are fetched separately, not inlined", %{html: html} do
    assert byte_size(html) < 150_000
    refute html =~ "suzuka_lap_trace\":{"
    refute html =~ ~r/cms_[0-9a-f]{8}/
  end

  test "serves its fonts and their licences", %{conn: conn} do
    for file <- ~w(routed-gothic.woff2 literata.woff2 OFL-RoutedGothic.txt OFL-Literata.txt) do
      assert get(conn, "/fonts/" <> file).status == 200, file
    end
  end

  defp escape(text), do: text |> Plug.HTML.html_escape() |> String.replace(" ", " ")

  defp unescape(text) do
    text
    |> String.replace("&quot;", "\"")
    |> String.replace("&#39;", "'")
    |> String.replace("&amp;", "&")
  end

  # The element whose opening tag carries `marker`, up to its closing tag at
  # the same depth: enough for the page's flat sections.
  defp section(html, marker) do
    [_, tag] = Regex.run(~r{<([a-z0-9]+)[^>]*#{Regex.escape(marker)}}, html)
    start = :binary.match(html, marker) |> elem(0)
    rest = binary_part(html, start, byte_size(html) - start)
    close_balanced(rest, tag)
  end

  defp close_balanced(html, tag) do
    ~r{<(/?)#{tag}[\s>]}
    |> Regex.scan(html, return: :index)
    |> Enum.reduce_while(1, fn [{at, _}, {_, closing}], depth ->
      depth = if closing == 1, do: depth - 1, else: depth + 1
      if depth == 0, do: {:halt, binary_part(html, 0, at)}, else: {:cont, depth}
    end)
    |> case do
      fragment when is_binary(fragment) -> fragment
      _depth -> html
    end
  end

  # What a reader of metric units reads: the measured originals, no US
  # equivalents, no tags.
  defp metric_text([_, inner]) do
    inner
    |> String.replace(~r{<span class="fig__(us|paren)">.*?</span>}s, "")
    |> String.replace(~r{<[^>]+>}, "")
    |> String.replace(" ", " ")
    |> String.replace(~r{\s+}, " ")
    |> String.trim()
  end
end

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

    test "keys the chart in one line under the title, and sets the byline after the legend",
         %{html: html} do
      cover = section(html, ~s(class="cover"))
      [strip] = Regex.run(~r{<p class="cover__strip".*?</p>}s, cover)

      assert strip =~ ~s(aria-hidden="true")
      for key <- ["Track", "Wind rings", "JMA", "Suzuka"], do: assert(strip =~ key)

      {legend_at, _} = :binary.match(cover, ~s(class="legend"))
      {byline_at, _} = :binary.match(cover, ~s(class="cover__byline"))
      assert legend_at < byline_at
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
    for family <- ["Fraunces", "Instrument Sans", "IBM Plex Mono"], do: assert(colophon =~ family)
  end

  test "is one English document with landmarks and a skip link", %{html: html} do
    assert html =~ ~s(<html lang="en")
    assert html =~ ~r{<a[^>]*class="skip-link"[^>]*href="#story"}
    assert html =~ ~r{<main[^>]*id="story"}
    assert html =~ ~r{<header[^>]*class="chrome"}
    assert html =~ ~r{<footer[^>]*class="colophon"}
  end

  test "indexes the chapters as links a keyboard can reach", %{html: html, story: story} do
    [nav] = Regex.run(~r{<nav class="chapter-index" aria-label="Chapters">.*?</nav>}s, html)

    for chapter <- story.chapters do
      assert nav =~ ~s(href="##{chapter.id}")
      assert nav =~ escape(chapter.title)
    end
  end

  test "rules the chapters along the bar, a rail the browser fills as the reader goes",
       %{html: html} do
    [bar] = Regex.run(~r{<header class="chrome">.*?</header>}s, html)

    assert bar =~ ~s(<nav class="chapter-index" aria-label="Chapters">)
    assert bar =~ ~r{<span class="chapter-index__fill" data-rail-fill="fill" aria-hidden="true">}
  end

  test "links back to the stories site from the bar and from the end card", %{html: html} do
    [bar] = Regex.run(~r{<header class="chrome">.*?</header>}s, html)

    assert bar =~
             ~r{<a class="chrome__home" href="https://stories.cruzdigitals.com">.*?Stories</a>}s

    [card] = Regex.run(~r{<section class="end-card".*?</section>}s, html)
    assert card =~ ~s(href="https://stories.cruzdigitals.com">Stories</a>)
    assert card =~ ~s(href="#story-title")
    assert card =~ ~s(href="#colophon-title")

    {card_at, _} = :binary.match(html, ~s(class="end-card"))
    {main_end, _} = :binary.match(html, "</main>")
    {colophon_at, _} = :binary.match(html, ~s(class="colophon"))
    assert main_end < card_at and card_at < colophon_at
  end

  test "is set dark, for the browser's own controls too", %{html: html} do
    assert html =~ ~s(<meta name="color-scheme" content="dark" />)
    assert html =~ ~s(<meta name="theme-color" content="#0b0a09" />)
  end

  test "says what continuing into the next chapter does", %{html: html} do
    [follow] = Regex.run(~r{<label class="narration__follow">.*?</label>}s, html)
    [_, described_by] = Regex.run(~r{aria-describedby="([^"]+)"}, follow)

    assert follow =~ ~r{Continue\s*<span class="narration__more">into next chapter</span>}
    refute follow =~ "Follow"

    assert html =~
             ~r{id="#{described_by}"[^>]*>#{Regex.escape(escape("When a chapter's narration ends"))}}
  end

  test "keeps the chart out of the accessibility tree", %{html: html} do
    assert html =~ ~r{<div[^>]*class="chart"[^>]*aria-hidden="true"}
    assert html =~ ~s(id="hm--story-map")
  end

  test "loads MapLibre's stylesheet and preloads the three faces", %{html: html} do
    assert html =~ ~s(href="/assets/maplibre-gl.css")

    for font <- ~w(fraunces instrument-sans ibm-plex-mono) do
      assert html =~
               ~r{<link[^>]*rel="preload"[^>]*href="/fonts/#{font}.woff2"[^>]*as="font"[^>]*crossorigin}
    end
  end

  describe "the records" do
    test "pins each chapter's records in a stage, a figure for each", %{html: html} do
      saturday = section(html, ~s(data-stage="saturday-the-empty-circuit-records"))

      assert saturday =~ ~s(data-from="2019-10-11T15:00:00Z")
      assert saturday =~ ~s(data-to="2019-10-12T15:00:00Z")

      for id <- ~w(rain pressure wind) do
        record = section(html, ~s(data-record="#{id}"))
        assert html =~ ~r{<figure[^>]*data-record="#{id}"}
        assert record =~ ~r{<figcaption[^>]*>.*<p class="record__title"}s
        assert record =~ ~r{<p class="record__source">Source: }
        assert record =~ ~r{<p class="record__alt">}
        assert record =~ ~r{<svg class="record__plot"[^>]*aria-hidden="true"}
      end
    end

    test "states each record's key values in its caption, not only in the drawing",
         %{html: html} do
      captions =
        for id <- ~w(rain pressure wind tategahana lap), into: %{} do
          [caption] =
            Regex.run(~r{<figcaption.*?</figcaption>}s, section(html, ~s(data-record="#{id}")))

          {id, caption}
        end

      assert captions["rain"] =~ ~s(<p class="record__alt">)
      assert captions["rain"] =~ ~s(<data class="fig" value="88.5" data-unit="mm">)
      assert captions["rain"] =~ ~s(<data class="fig" value="922.5" data-unit="mm">)
      assert captions["pressure"] =~ ~s(<data class="fig" value="982.8" data-unit="hPa">)
      assert captions["wind"] =~ ~s(<data class="fig" value="8.3" data-unit="m/s">)
      assert captions["wind"] =~ ~s(<data class="fig" value="18.5" data-unit="m/s">)
      assert captions["tategahana"] =~ ~s(<data class="fig" value="12.46" data-unit="m">)
      assert captions["tategahana"] =~ ~s(<data class="fig" value="10.75" data-unit="m">)
      assert captions["lap"] =~ "1:27.064"
    end

    test "titles each record with its finding, in the reader's units", %{html: html} do
      rain = section(html, ~s(data-record="rain"))

      assert rain =~ "Hakone had ten times the rain that fell near the circuit"
      assert rain =~ ~s(<data class="fig" value="922.5" data-unit="mm">)

      assert section(html, ~s(data-record="pressure")) =~
               ~s(<data class="fig" value="982.8" data-unit="hPa">)
    end

    test "gives the Tategahana readings as a table", %{html: html} do
      river = section(html, ~s(data-record="tategahana"))

      assert river =~ ~r{<table class="visually-hidden">}
      assert length(Regex.scan(~r{<tr>}, river)) == 7
      assert river =~ "Sun 13 Oct, 03:20"
      assert river =~ ~s(data-planned="10.75")
    end

    test "labels the lap a reconstruction and offers to play it", %{html: html} do
      lap = section(html, ~s(data-stage="sunday-10-am-records"))

      assert lap =~ "Illustrative reconstruction, not official telemetry"
      assert lap =~ "1:27.064"
      assert lap =~ ~r{<button[^>]*class="play"[^>]*data-lap-play[^>]*aria-pressed="false"}
      assert lap =~ "Play lap"
    end

    test "sets the timeline as a list, each event with its date, rating and text", %{html: html} do
      timeline = section(html, ~s(data-timeline=))
      events = Regex.scan(~r{<li class="event[^"]*"}, timeline)

      assert length(events) == 12
      assert timeline =~ ~s(<time class="event__date" datetime="1958-09-26">26 Sep 1958</time>)
      assert timeline =~ ~s(data-from="1959-12-01" data-to="1959-12-31")
      assert timeline =~ ~s(data-precision="month")
      refute timeline =~ "event--circa"
      assert timeline =~ "Disruption 4 of 5: a full day of track activity cancelled"

      assert timeline =~
               "The race is run in heavy rain and stopped after Jules Bianchi&#39;s accident. The FIA Accident Panel reported in December 2014."
    end

    test "keys the timeline's rating under its heading and rates only race weekends",
         %{html: html} do
      timeline = section(html, ~s(data-timeline=))
      [caption] = Regex.run(~r{<figcaption.*?</figcaption>}s, timeline)

      assert caption =~ "Disruption to the race weekend, our editorial rating, 1–5"
      assert timeline =~ ~s(<time class="event__date" datetime="1962-09">Sep 1962</time>)
      assert length(Regex.scan(~r{class="event__rating"}, timeline)) == 5
    end

    test "marks each note for the runtime", %{html: html} do
      assert section(html, ~s(id="where-the-storm-landed")) =~
               ~r{<div class="note" data-mark="p2"}
    end
  end

  test "notes on the legend that the wind rings are an estimate, in the reader's units",
       %{html: html} do
    [legend] = Regex.run(~r{<div class="legend".*?</dl>.*?</div>}s, html)

    assert legend =~ ~s(<p class="legend__note")
    assert legend =~ "not winds measured at any place"
    assert legend =~ ~s(<span class="fig__us">19\u00a0mph</span>)
    assert legend =~ ~s(<span class="fig__orig">18.5\u00a0m/s</span>)
  end

  test "credits the basemap in the margin under the chart, where no note covers it",
       %{html: html} do
    [margin] = Regex.run(~r{<div class="chart-margin".*?</div>}s, html)

    assert margin =~ ~s(<p class="chart-credit">)
    assert margin =~ "OpenFreeMap"
    assert margin =~ "© OpenMapTiles"
    assert margin =~ "© OpenStreetMap contributors"
    refute html =~ "HoloMap.Control.Attribution"
  end

  test "sets each chapter in its own accent, numbered among the others",
       %{html: html, story: story} do
    count = length(story.chapters)

    for {chapter, n} <- Enum.with_index(story.chapters, 1) do
      assert html =~
               ~r{<section[^>]*id="#{chapter.id}"[^>]*style="--accent: #{chapter.accent}"}

      [_, section] = Regex.split(~r{<section[^>]*id="#{chapter.id}"}, html, parts: 2)

      assert section =~
               ~r{\A[^>]*>\s*<div class="note note--lead">\s*<p class="chapter__kicker">Chapter #{n} of #{count}</p>}
    end
  end

  test "starts with no active chapter", %{html: html} do
    refute html =~ "aria-current"
  end

  test "stays light: the datasets are fetched separately, not inlined", %{html: html} do
    # The records' text alternatives are in the page, and in its state.
    assert byte_size(html) < 200_000
    assert byte_size(:zlib.gzip(html)) < 40_000
    refute html =~ "suzuka_lap_trace\":{"
    refute html =~ ~r/cms_[0-9a-f]{8}/
  end

  test "serves its fonts and their licences", %{conn: conn} do
    for file <-
          ~w(fraunces.woff2 instrument-sans.woff2 ibm-plex-mono.woff2 OFL-Fraunces.txt OFL-InstrumentSans.txt OFL-IBMPlexMono.txt FONTLOG.txt) do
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

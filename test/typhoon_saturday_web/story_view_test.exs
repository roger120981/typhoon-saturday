defmodule TyphoonSaturdayWeb.StoryViewTest do
  use ExUnit.Case, async: true

  alias TyphoonSaturday.Content
  alias TyphoonSaturdayWeb.StoryView

  setup_all do
    %{view: StoryView.build(Content.story())}
  end

  test "splits each paragraph into text and figures", %{view: view} do
    [_first, _second, saturday | _] = view.chapters
    [%{kind: :note, segments: yokkaichi} | _] = saturday.blocks

    assert [
             %{kind: :text},
             %{kind: :figure, value: "88.5", unit: "mm", us: "3.48 in"},
             %{kind: :text},
             %{kind: :figure, value: "18.5", unit: "m/s"},
             %{kind: :text},
             %{kind: :figure, value: "8.3", unit: "m/s", us: "19\u00a0mph"},
             %{kind: :text}
           ] = yokkaichi
  end

  test "says in chapter 3 that the wind rings are an estimate, not winds measured",
       %{view: view} do
    saturday = chapter(view, "saturday-the-empty-circuit")
    [%{kind: :note, segments: yokkaichi} | _] = saturday.blocks

    assert Enum.map_join(yokkaichi, & &1.text) =~
             "The rings on the chart are the Joint Typhoon Warning Center's estimate of the farthest reach " <>
               "of 34-, 50- and 64-knot one-minute winds in each quarter of the storm, not winds measured at any place; " <>
               "at Yokkaichi the strongest 10-minute mean wind was 8.3 m/s."
  end

  test "notes on the legend what the wind rings are, against the winds measured near the circuit",
       %{view: view} do
    note = view.rings_note

    assert Enum.map_join(note, & &1.text) =~
             "JTWC's estimate of the farthest reach of 34-, 50- and 64-knot one-minute winds in each quarter of the storm, not winds measured at any place."

    assert Enum.map_join(note, & &1.text) =~ "At Yokkaichi, near the circuit,"
    assert %{us: "19\u00a0mph"} = Enum.find(note, &(&1[:value] == "8.3"))
    assert %{us: "41\u00a0mph"} = Enum.find(note, &(&1[:value] == "18.5"))
  end

  test "hands each chapter's accent to the stylesheet, which tunes it to the page's palette" do
    story = Content.story()
    view = StoryView.build(story)

    for {chapter, shown} <- Enum.zip(story.chapters, view.chapters) do
      assert shown.style == "--accent: #{chapter.accent}", chapter.id
    end
  end

  test "numbers each chapter among the seven", %{view: view} do
    assert Enum.map(view.chapters, & &1.kicker) ==
             for(n <- 1..7, do: "Chapter #{n} of 7")
  end

  test "gives each chapter its camera as JSON for the browser", %{view: view} do
    [first | _] = view.chapters

    assert %{"center" => [_, _], "zoom" => _, "mode" => _} = Jason.decode!(first.camera)
    assert %{"center" => [_, _], "zoom" => _} = Jason.decode!(view.cover.camera)
  end

  test "writes a narration's length and its cues for the transcript", %{view: view} do
    [first | _] = view.chapters

    assert %{media_url: "/audio/narration/01.mp3", length: "0:29", cues: [cue | _]} =
             first.narration

    assert %{start: "0.0", end: "7.9", text: "In the first week" <> _} = cue
  end

  test "puts the story's first notice on the cover", %{view: view} do
    assert view.cover.notice |> Enum.map_join(& &1.text) =~ "Unofficial."
  end

  test "rules the race weekend, Saturday struck", %{view: view} do
    assert Enum.map(view.days, &{&1.label, &1.struck}) == [
             {"Thu 10", false},
             {"Fri 11", false},
             {"Sat 12", true},
             {"Sun 13", false}
           ]
  end

  describe "the chapters' records" do
    test "chapter 3 pins Saturday's three instrument records after its second paragraph",
         %{view: view} do
      saturday = chapter(view, "saturday-the-empty-circuit")

      assert [%{kind: :note, mark: "p2"}, %{kind: :stage} = stage, %{kind: :note, mark: "p3"}] =
               saturday.blocks

      assert Enum.map(stage.records, & &1.id) == ["rain", "pressure", "wind"]
      assert stage.from == "2019-10-11T15:00:00Z"
      assert stage.to == "2019-10-12T15:00:00Z"
    end

    test "states each record's finding in its title, from the data", %{view: view} do
      %{records: [rain, pressure, wind]} = stage(view, "saturday-the-empty-circuit")

      assert text(rain.title) =~ "Hakone had ten times the rain"
      assert figures(rain.summary) == [{"88.5", "mm"}, {"922.5", "mm"}]
      assert text(pressure.title) =~ "982.8 hPa"
      assert text(pressure.title) =~ "18:50"
      assert text(wind.title) =~ "18.5 m/s"
      assert text(wind.title) =~ "22:00"
      assert text(wind.summary) =~ "8.3 m/s"
    end

    test "gives every record a source line", %{view: view} do
      for id <- ~w(saturday-the-empty-circuit where-the-storm-landed sunday-10-am),
          record <- stage(view, id).records do
        assert record.source =~ "Source:" or record.source =~ "Reconstruction:", record.id
      end
    end

    test "chapter 4 pins the Tategahana record, its readings as a table", %{view: view} do
      %{records: [river]} = stage(view, "where-the-storm-landed")

      assert river.id == "tategahana"
      assert text(river.title) =~ "12.46 m"
      assert length(river.table) == 6

      assert %{time: "Sun 13 Oct, 03:20", level: [%{kind: :figure, value: "12.46"}]} =
               Enum.at(river.table, 4)

      assert text(river.summary) =~ "10.75 m"
      assert text(river.summary) =~ "The highest, 12.46 m, at 03:20 JST on Sunday 13 October."
      assert text(river.summary) =~ "sparse"
    end

    test "chapter 5 pins the reconstructed lap, labelled as such, with its time", %{view: view} do
      %{records: [lap], play: true} = stage(view, "sunday-10-am")

      assert lap.id == "lap"
      assert lap.notice == "Illustrative reconstruction, not official telemetry"
      assert text(lap.title) =~ "1:27.064"
      assert text(lap.title) =~ "slowest at 81.5 km/h"
      assert text(lap.title) =~ ~r/2\.75 km into the lap\z/
      assert text(lap.summary) =~ "5.8 km"
    end

    test "chapter 6 closes on the timeline, each date at the precision it is known",
         %{view: view} do
      %{blocks: blocks} = chapter(view, "it-had-happened-before")
      assert %{kind: :timeline} = timeline = List.last(blocks)

      assert length(timeline.events) == 12
      assert hd(timeline.events).date == "26 Sep 1958"
      assert Enum.find(timeline.events, &(&1.precision == "month")).date == "Dec 1959"
      assert Enum.find(timeline.events, &(&1.precision == "year")).date == "1962"
      assert List.last(timeline.events).date == "7 Apr 2024"
      assert text(timeline.title) =~ "2004 and 2019"

      bianchi = Enum.find(timeline.events, &(&1.key == "race_2014_heavy_rain"))

      assert bianchi.text ==
               "The race is run in heavy rain and stopped after Jules Bianchi's accident. The FIA Accident Panel reported in December 2014."

      assert bianchi.rating == 3
    end

    test "chapter 6 prints each date only as precisely as our sources confirm it",
         %{view: view} do
      %{blocks: blocks} = chapter(view, "it-had-happened-before")
      %{events: events} = List.last(blocks)
      completed = Enum.find(events, &(&1.key == "circuit_completed"))

      assert completed.date == "Sep 1962"
      assert completed.precision == "month"
      assert {completed.from, completed.to} == {"1962-09-01", "1962-09-30"}
      assert completed.check == nil

      proposed = Enum.find(events, &(&1.key == "circuit_proposed"))
      assert proposed.check == "not confirmed by our sources"
    end

    test "chapter 6 rates only race weekends, and says what the rating is",
         %{view: view} do
      %{blocks: blocks} = chapter(view, "it-had-happened-before")
      timeline = List.last(blocks)

      assert timeline.key == "Disruption to the race weekend, our editorial rating, 1–5"
      refute Enum.any?(timeline.scale, &(&1.value == 0))

      for key <- ~w(kanogawa_typhoon circuit_completed race_2024_spring) do
        assert Enum.find(timeline.events, &(&1.key == key)).rating == nil, key
      end

      assert Enum.find(timeline.events, &(&1.key == "saturday_cancelled_2019")).rating == 4
    end
  end

  defp chapter(view, id), do: Enum.find(view.chapters, &(&1.id == id))

  defp stage(view, id),
    do: view |> chapter(id) |> Map.fetch!(:blocks) |> Enum.find(&(&1.kind == :stage))

  defp text(segments), do: Enum.map_join(segments, & &1.text)

  defp figures(segments),
    do: for(%{kind: :figure, value: value, unit: unit} <- segments, do: {value, unit})
end

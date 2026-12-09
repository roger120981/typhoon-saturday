defmodule TyphoonSaturday.CMS.SeedTest do
  use ExUnit.Case, async: true

  alias TyphoonSaturday.CMS.Entry
  alias TyphoonSaturday.CMS.Model
  alias TyphoonSaturday.CMS.Seed
  alias TyphoonSaturday.PluginFields

  setup_all do
    %{entries: Seed.entries()}
  end

  defp of_type(entries, type), do: Enum.filter(entries, &(&1.type == type))
  defp entry(entries, type, key), do: Enum.find(entries, &(&1.type == type and &1.key == key))

  test "builds the whole story, one entry per item, in load order", %{entries: entries} do
    counts = entries |> Enum.frequencies_by(& &1.type)

    assert counts == %{
             "story" => 1,
             "chapter" => 7,
             "storm_track" => 1,
             "series" => 7,
             "map_layer" => 3,
             "lap" => 1,
             "shot" => 3,
             "timeline_event" => 12
           }

    order = Enum.map(entries, &Enum.find_index(Model.api_ids(), fn t -> t == &1.type end))
    assert order == Enum.sort(order)

    keys = Enum.map(entries, &{&1.type, &1.key})
    assert keys == Enum.uniq(keys)
  end

  test "every value is a field of its type and every plugin value passes its plugin's rules",
       %{entries: entries} do
    for %Entry{type: type, data: data} <- entries do
      names = type |> Model.fields() |> Enum.map(& &1.name)

      assert Map.keys(data) -- names == [], "#{type} has unknown fields"
      assert PluginFields.errors(type, data) == []

      for %{name: name, required: true} <- Model.fields(type),
          do: assert(data[name] not in [nil, ""])
    end
  end

  test "relations point at entries that exist", %{entries: entries} do
    for %Entry{type: type, relations: relations} = e <- entries, {field, keys} <- relations do
      target = Model.field(type, field).target

      for key <- keys do
        assert entry(entries, target, key), "#{type} #{e.key}.#{field} -> missing #{key}"
      end
    end
  end

  test "every entry stays well under the CMS entry cap", %{entries: entries} do
    for e <- entries, do: assert(Entry.data_bytes(e) < 1_000_000, "#{e.type} #{e.key}")
  end

  test "carries the real chapter copy, accents and cameras", %{entries: entries} do
    chapters = entries |> of_type("chapter") |> Enum.sort_by(& &1.data["position"])

    assert Enum.map(chapters, & &1.data["title"]) == [
             "A storm the size of a country",
             "Friday: the call",
             "Saturday: the empty circuit",
             "Where the storm landed",
             "Sunday, 10 a.m.",
             "It had happened before",
             "Credits and method"
           ]

    for c <- chapters do
      paragraphs = String.split(c.data["body"], "\n\n")
      assert length(paragraphs) in 2..4, "#{c.key} has #{length(paragraphs)} paragraphs"
      assert c.data["accent"] =~ ~r/\A#[0-9a-f]{6}\z/
    end

    landed = entry(entries, "chapter", "where-the-storm-landed")
    assert landed.data["accent"] == "#b3261e"

    assert landed.data["body"] =~
             "91 dead and 3 missing (Fire and Disaster Management Agency figures as of 10 April 2020)"

    saturday = entry(entries, "chapter", "saturday-the-empty-circuit")
    assert saturday.data["body"] =~ "By our estimate"
    assert saturday.data["body"] =~ "193 km"
    assert saturday.data["body"] =~ "192 km"

    sunday = entry(entries, "chapter", "sunday-10-am")
    assert sunday.data["body"] =~ "illustrative reconstruction, not official telemetry"

    story = entry(entries, "story", "story")
    refute story.data["title"] =~ "F1"
    assert Enum.any?(story.data["notices"], &(&1 =~ "Unofficial"))

    assert "This page counts visits without cookies and does not collect personal data." in story.data[
             "notices"
           ]
  end

  test "transcripts come from the narration cues and point at the served recordings",
       %{entries: entries} do
    for {c, n} <-
          entries
          |> of_type("chapter")
          |> Enum.sort_by(& &1.data["position"])
          |> Enum.with_index(1) do
      assert c.data["narration"]["media_url"] == "/audio/narration/0#{n}.mp3"
      assert File.exists?("priv/static" <> c.data["narration"]["media_url"])
    end
  end

  test "labels the lap as an illustrative reconstruction", %{entries: entries} do
    lap = entry(entries, "lap", "suzuka_lap_trace")

    assert lap.data["notice"] =~ "Illustrative reconstruction, not official telemetry"
    assert lap.data["lap_time_s"] == 87.064
    assert lap.data["provenance"] == "reconstructed"
  end

  test "the closest approach layer is the manifest's estimate", %{entries: entries} do
    layer = entry(entries, "map_layer", "closest_approach")

    distances =
      for f <- layer.data["geojson"]["features"], d = f["properties"]["distance_km"], do: d

    assert Enum.sort(Enum.uniq(distances)) == [192, 193]
    assert layer.data["title"] =~ "estimate"
  end

  test "shots aim at points of the reconstructed lap", %{entries: entries} do
    samples = entry(entries, "lap", "suzuka_lap_trace").data["trace"]["samples"]
    points = MapSet.new(samples, fn [_t, _s, x, z | _] -> {x, z} end)

    for shot <- of_type(entries, "shot") do
      [x, y, z] = shot.data["shot"]["target"]
      assert y == 0
      assert MapSet.member?(points, {x, z}), "#{shot.key} target is not on the lap"
    end
  end

  test "rates disruption to the race weekend only, 0 where it does not apply",
       %{entries: entries} do
    events = of_type(entries, "timeline_event")

    for e <- events, do: assert(e.data["disruption"] in 0..5)

    for key <- ~w(kanogawa_typhoon isewan_typhoon circuit_completed race_2024_spring) do
      assert entry(entries, "timeline_event", key).data["disruption"] == 0
    end

    assert entry(entries, "timeline_event", "saturday_cancelled_2019").data["disruption"] == 4
  end

  test "is deterministic and hashes what it sends", %{entries: entries} do
    again = Seed.entries()

    assert Enum.map(again, & &1.data["seed_hash"]) == Enum.map(entries, & &1.data["seed_hash"])

    for e <- entries do
      assert e.data["seed_hash"] =~ ~r/\A[0-9a-f]{64}\z/
      assert Entry.hash(e) == e.data["seed_hash"]
    end

    [first | _] = entries
    changed = %{first | data: Map.put(first.data, "title", "Changed")}
    refute Entry.hash(changed) == first.data["seed_hash"]
  end
end

defmodule TyphoonSaturday.Data.BuildTest do
  @moduledoc """
  The committed files in `data/out` must be exactly what `mix data.build`
  produces from `data/raw`, and every plugin value must pass the CMS rules
  (see `TyphoonSaturday.PluginShapes` for the validator files they come from).
  """

  use ExUnit.Case, async: true

  alias TyphoonSaturday.Data.Build
  alias TyphoonSaturday.PluginShapes

  @rendered Build.render("data/raw")
  @plugin_types %{
    "storm-track-field" => :storm_track,
    "time-series-field" => :time_series,
    "geojson-field" => :geojson,
    "lap-trace-field" => :lap_trace,
    "fuzzy-date-field" => :fuzzy_date
  }

  test "data/out holds exactly the freshly built files, byte for byte" do
    assert Enum.sort(File.ls!("data/out")) == @rendered |> Enum.map(&elem(&1, 0)) |> Enum.sort()

    for {file, content} <- @rendered do
      assert File.read!(Path.join("data/out", file)) == content,
             "data/out/#{file} is stale; run `mix data.build`"
    end
  end

  test "building twice gives the same bytes" do
    assert Build.render("data/raw") == @rendered
  end

  test "the manifest describes every output file" do
    manifest = @rendered |> List.keyfind!("manifest.json", 0) |> elem(1) |> Jason.decode!()
    described = Enum.map(manifest["items"], & &1["file"])

    assert Enum.sort(described) ==
             @rendered |> Enum.map(&elem(&1, 0)) |> List.delete("manifest.json") |> Enum.sort()

    for item <- manifest["items"] do
      assert item["kind"] in ~w(edited derived reconstructed), item["file"]
      assert item["credit"] != "", item["file"]
      assert item["sources"] != [], item["file"]
      assert Enum.all?(item["sources"], &Map.has_key?(manifest["sources"], &1)), item["file"]

      for {_id, source} <- manifest["sources"] do
        assert source["url"] =~ ~r{\Ahttps://}
        assert source["retrieved"] == "2026-12-08"
        assert source["licence"] != ""
      end
    end
  end

  test "the lap trace is flagged as a reconstruction with its local frame documented" do
    manifest = @rendered |> List.keyfind!("manifest.json", 0) |> elem(1) |> Jason.decode!()
    item = Enum.find(manifest["items"], &(&1["file"] == "suzuka_lap_trace.json"))

    assert item["field_type"] == "lap-trace-field"
    assert item["kind"] == "reconstructed"
    assert item["notice"] == "Illustrative reconstruction, not official telemetry"
    assert item["lap_time_s"] == 87.064

    frame = item["projection"]
    assert frame["origin_lnglat"] == [136.5327, 34.8437]
    assert frame["rotation_deg"] == 0
    assert frame["axes"] =~ "x east"
    assert item["conventions"]["yaw"] =~ "north"
    assert item["conventions"]["steer"] =~ "right"
  end

  test "every plugin value passes its CMS field rules and fits in one entry" do
    manifest = @rendered |> List.keyfind!("manifest.json", 0) |> elem(1) |> Jason.decode!()

    for %{"field_type" => field_type, "file" => file} <- manifest["items"],
        type = @plugin_types[field_type] do
      value = @rendered |> List.keyfind!(file, 0) |> elem(1) |> Jason.decode!()

      for value <- values_at(value, item_path(manifest, file)) do
        assert PluginShapes.validate(type, value) == :ok, "#{file} (#{field_type})"
        assert PluginShapes.entry_bytes_ok?(value), "#{file} is over the entry cap"
      end
    end
  end

  test "the timeline holds one fuzzy-date value per event" do
    manifest = @rendered |> List.keyfind!("manifest.json", 0) |> elem(1) |> Jason.decode!()
    item = Enum.find(manifest["items"], &(&1["file"] == "timeline.json"))

    assert item["field_type"] == "fuzzy-date-field"
    assert item["value_path"] == "events[].date"
    assert item["kind"] == "edited"
  end

  defp item_path(manifest, file) do
    manifest["items"] |> Enum.find(&(&1["file"] == file)) |> Map.get("value_path")
  end

  defp values_at(value, nil), do: [value]
  defp values_at(value, "events[].date"), do: Enum.map(value["events"], & &1["date"])
end

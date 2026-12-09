defmodule TyphoonSaturday.Data.CircuitTest do
  @moduledoc """
  The Suzuka centreline stitched from OSM relation 284570, checked for
  length, closure and driving order, and against the rules of
  `plugins/geojson-field/backend/field_plugin.ex`.
  """

  use ExUnit.Case, async: true

  alias TyphoonSaturday.Data.{Circuit, Geo}
  alias TyphoonSaturday.PluginShapes

  @osm Circuit.load("data/raw")
  @lap Circuit.lap(@osm)
  @proj Geo.projection(Circuit.centre(@osm))

  defp local(points), do: Enum.map(points, &Geo.to_local(@proj, &1))

  test "uses every track way of the relation once" do
    assert length(@lap.way_ids) == 40
    assert Enum.uniq(@lap.way_ids) == @lap.way_ids
    refute Circuit.pit_lane_way_id() in @lap.way_ids
  end

  test "is closed and 5,807 m long within 1%" do
    assert hd(@lap.points) == List.last(@lap.points)
    assert_in_delta @lap.length_m, 5807, 58.07
  end

  test "follows the driving direction: corners 1 to 18 in order, Turn 1 to the right" do
    corners =
      for id <- @lap.way_ids,
          n = @osm.ways[id].tags["raceway:corner_number"],
          do: String.to_integer(n)

    assert hd(corners) == 1
    assert List.last(corners) == 18
    assert corners == Enum.sort(corners)

    # Turns 1 and 2 (about 56 and 106 degrees) both bend right: a clockwise start.
    assert turning(local(@osm.ways[183_391_643].points)) < -0.5
    assert turning(local(@osm.ways[183_391_644].points)) < -1.5
  end

  test "crosses itself exactly once, at the figure-of-eight bridge" do
    assert @lap.points |> local() |> crossings() == 1
  end

  test "starts at the derived start line on the main straight, opposite the pit building" do
    [start | _] = @lap.points
    assert start == @lap.start_finish

    straight = local(@osm.ways[Circuit.main_straight_way_id()].points)
    {_point, _segment, offset} = Geo.closest_on_polyline(straight, Geo.to_local(@proj, start))

    straight_length =
      straight
      |> Enum.chunk_every(2, 1, :discard)
      |> Enum.map(fn [a, b] -> dist(a, b) end)
      |> Enum.sum()

    assert offset > 0.3 * straight_length and offset < 0.8 * straight_length
    assert Enum.at(@lap.way_ids, 1) == 183_391_643, "the first corner after the line is Turn 1"
  end

  test "the GeoJSON value: centreline and pit lane, valid for the geojson field" do
    value = Circuit.geojson(@osm)
    assert PluginShapes.validate(:geojson, value) == :ok
    assert PluginShapes.entry_bytes_ok?(value)

    [track, pit] = value["features"]
    assert track["geometry"]["type"] == "LineString"
    assert track["properties"]["role"] == "centreline"
    assert hd(track["geometry"]["coordinates"]) == List.last(track["geometry"]["coordinates"])
    assert track["properties"]["start_finish"] == Tuple.to_list(@lap.start_finish)

    assert pit["properties"]["role"] == "pit_lane"
    assert pit["properties"]["osm_way"] == Circuit.pit_lane_way_id()

    # Pit entry leaves the track after the final chicane; pit exit joins it where Turn 1 begins.
    [entry | _] = pit["geometry"]["coordinates"]
    assert List.to_tuple(entry) in @osm.ways[183_391_640].points

    assert List.to_tuple(List.last(pit["geometry"]["coordinates"])) ==
             hd(@osm.ways[183_391_643].points)
  end

  test "the circuit centre is the centre of the relation's bounding box" do
    assert Circuit.centre(@osm) == {136.5327, 34.8437}
  end

  defp dist({x1, z1}, {x2, z2}), do: :math.sqrt((x2 - x1) ** 2 + (z2 - z1) ** 2)

  # Sum of signed heading changes in an x-east / y-north frame (z is south).
  defp turning(points) do
    points
    |> Enum.map(fn {x, z} -> {x, -z} end)
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.map(fn [{x1, y1}, {x2, y2}] -> :math.atan2(y2 - y1, x2 - x1) end)
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.map(fn [a, b] -> :math.atan2(:math.sin(b - a), :math.cos(b - a)) end)
    |> Enum.sum()
  end

  defp crossings(points) do
    segments = points |> Enum.chunk_every(2, 1, :discard) |> Enum.with_index()
    n = length(segments)

    for {s1, i} <- segments,
        {s2, j} <- segments,
        j > i + 1,
        not (i == 0 and j == n - 1),
        cross?(s1, s2),
        reduce: 0 do
      count -> count + 1
    end
  end

  defp cross?([p1, p2], [p3, p4]) do
    d1 = orient(p3, p4, p1)
    d2 = orient(p3, p4, p2)
    d3 = orient(p1, p2, p3)
    d4 = orient(p1, p2, p4)
    d1 * d2 < 0 and d3 * d4 < 0
  end

  defp orient({ax, ay}, {bx, by}, {cx, cy}), do: (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
end

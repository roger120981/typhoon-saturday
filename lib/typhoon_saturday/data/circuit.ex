defmodule TyphoonSaturday.Data.Circuit do
  @moduledoc """
  The Suzuka circuit from OpenStreetMap: relation 284570 ("Suzuka
  International Racing Course"), as returned by the Overpass API with the
  geometry of its member ways.

  The relation's unnamed-role members are the `highway=raceway`, `oneway=yes`
  ways of the full circuit, each drawn in the driving direction. `lap/1`
  chains them end to start, beginning with the main straight. The
  figure-of-eight crossover needs no special case: the upper track crosses on
  a bridge way that shares no vertex with the lower one, so following shared
  end points traces the real lap.

  OSM has no element for the start/finish (control) line at Suzuka, so its
  position is derived: the point of the main straight nearest to the centroid
  of the OSM "Pit Building" (way 184422099). The control line crosses the pit
  straight in front of that building; the derived point is approximate, to
  within several tens of metres.
  """

  alias TyphoonSaturday.Data.Geo

  @relation_file "osm/suzuka_relation_284570.json"
  @pit_building_file "osm/suzuka_pit_building_184422099.json"
  @relation_id 284_570
  @pit_lane 120_917_578
  @main_straight 183_391_665
  @pit_building 184_422_099
  @attribution "© OpenStreetMap contributors, ODbL 1.0"

  def relation_id, do: @relation_id
  def pit_lane_way_id, do: @pit_lane
  def main_straight_way_id, do: @main_straight

  @doc "Reads the relation and the pit building from `raw`."
  @spec load(Path.t()) :: map()
  def load(raw) do
    elements =
      raw
      |> Path.join(@relation_file)
      |> File.read!()
      |> Jason.decode!()
      |> Map.fetch!("elements")

    relation = Enum.find(elements, &(&1["type"] == "relation" and &1["id"] == @relation_id))

    ways =
      for %{"type" => "way"} = way <- elements, into: %{} do
        {way["id"],
         %{tags: way["tags"] || %{}, points: Enum.map(way["geometry"], &{&1["lon"], &1["lat"]})}}
      end

    building =
      raw
      |> Path.join(@pit_building_file)
      |> File.read!()
      |> Jason.decode!()
      |> Map.fetch!("elements")
      |> Enum.find(&(&1["id"] == @pit_building))

    %{
      members: Enum.map(relation["members"], &{&1["ref"], &1["role"]}),
      ways: ways,
      pit_building: Enum.map(building["geometry"], &{&1["lon"], &1["lat"]})
    }
  end

  @doc """
  Centre of the bounding box of every member way, rounded to 4 decimals:
  the reference point of the circuit and the origin of its local frame.
  """
  @spec centre(map()) :: {float(), float()}
  def centre(osm) do
    points = Enum.flat_map(osm.members, fn {id, _role} -> osm.ways[id].points end)
    {lngs, lats} = Enum.unzip(points)

    {Float.round((Enum.min(lngs) + Enum.max(lngs)) / 2, 4),
     Float.round((Enum.min(lats) + Enum.max(lats)) / 2, 4)}
  end

  @doc """
  The lap: the ordered way ids (main straight first), the closed centreline
  from the start/finish line back to it, the start/finish point and the
  length in metres.
  """
  @spec lap(map()) :: map()
  def lap(osm) do
    proj = Geo.projection(centre(osm))
    way_ids = chain(osm)
    loop = Enum.reduce(way_ids, [], fn id, acc -> join(acc, osm.ways[id].points) end)
    start = start_finish(osm, proj)

    {_q, segment, _along} =
      Geo.closest_on_polyline(Enum.map(loop, &Geo.to_local(proj, &1)), Geo.to_local(proj, start))

    open = Enum.drop(loop, -1)
    points = [start | Enum.drop(open, segment + 1)] ++ Enum.take(open, segment + 1) ++ [start]

    %{
      way_ids: way_ids,
      points: points,
      start_finish: start,
      length_m: points |> Enum.map(&Geo.to_local(proj, &1)) |> Geo.planar_length()
    }
  end

  @doc "The geojson-field value: the centreline and the pit lane."
  @spec geojson(map()) :: map()
  def geojson(osm) do
    lap = lap(osm)
    proj = Geo.projection(centre(osm))
    pit = osm.ways[@pit_lane].points

    %{
      "type" => "FeatureCollection",
      "features" => [
        feature(lap.points, %{
          "id" => "suzuka_centreline",
          "role" => "centreline",
          "name" => "Suzuka International Racing Course, full circuit centreline",
          "length_m" => Float.round(lap.length_m, 1),
          "direction" =>
            "Driving direction, from the start/finish line back to it. Turn 1 is a right-hander " <>
              "(clockwise start); the figure-of-eight crossover is a bridge.",
          "start_finish" => Tuple.to_list(lap.start_finish),
          "start_finish_method" =>
            "Approximate. OSM has no element for the control line; taken as the point of the " <>
              "main straight (way #{@main_straight}) nearest to the centroid of the OSM Pit " <>
              "Building (way #{@pit_building}).",
          "osm_relation" => @relation_id,
          "osm_ways" => lap.way_ids,
          "attribution" => @attribution
        }),
        feature(pit, %{
          "id" => "suzuka_pit_lane",
          "role" => "pit_lane",
          "name" => "Pit lane",
          "length_m" =>
            pit |> Enum.map(&Geo.to_local(proj, &1)) |> Geo.planar_length() |> Float.round(1),
          "direction" =>
            "Driving direction, from the pit entry after the final chicane to the pit exit at Turn 1.",
          "osm_way" => @pit_lane,
          "attribution" => @attribution
        })
      ]
    }
  end

  defp feature(points, properties) do
    %{
      "type" => "Feature",
      "properties" => properties,
      "geometry" => %{"type" => "LineString", "coordinates" => Enum.map(points, &Tuple.to_list/1)}
    }
  end

  defp chain(osm) do
    track = for {id, ""} <- osm.members, do: id

    if osm.ways[@main_straight].tags["name:en"] != "Main straight",
      do: raise(ArgumentError, "way #{@main_straight} is not the main straight")

    starts = Map.new(track, &{hd(osm.ways[&1].points), &1})

    if map_size(starts) != length(track),
      do: raise(ArgumentError, "two track ways start at the same point")

    order = follow(osm, starts, [@main_straight])

    if Enum.sort(order) != Enum.sort(track),
      do: raise(ArgumentError, "the lap does not use every track way of the relation")

    order
  end

  defp follow(osm, starts, [current | _] = acc) do
    case Map.fetch(starts, List.last(osm.ways[current].points)) do
      {:ok, @main_straight} ->
        Enum.reverse(acc)

      {:ok, next} ->
        if next in acc,
          do: raise(ArgumentError, "loop at way #{next}"),
          else: follow(osm, starts, [next | acc])

      :error ->
        raise ArgumentError, "the track breaks after way #{current}"
    end
  end

  defp join([], points), do: points

  defp join(acc, [first | rest]),
    do: if(List.last(acc) == first, do: acc ++ rest, else: acc ++ [first | rest])

  defp start_finish(osm, proj) do
    centroid = osm.pit_building |> Enum.map(&Geo.to_local(proj, &1)) |> polygon_centroid()
    straight = Enum.map(osm.ways[@main_straight].points, &Geo.to_local(proj, &1))
    {point, _segment, _along} = Geo.closest_on_polyline(straight, centroid)
    {lng, lat} = Geo.to_lnglat(proj, point)
    {Float.round(lng, 7), Float.round(lat, 7)}
  end

  defp polygon_centroid(ring) do
    {area2, cx, cy} =
      ring
      |> Enum.chunk_every(2, 1, :discard)
      |> Enum.reduce({0.0, 0.0, 0.0}, fn [{x1, y1}, {x2, y2}], {a, cx, cy} ->
        cross = x1 * y2 - x2 * y1
        {a + cross, cx + (x1 + x2) * cross, cy + (y1 + y2) * cross}
      end)

    {cx / (3 * area2), cy / (3 * area2)}
  end
end

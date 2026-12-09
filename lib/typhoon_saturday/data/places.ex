defmodule TyphoonSaturday.Data.Places do
  @moduledoc """
  The story's places as a geojson-field value: one Point feature each for the
  circuit, the two JMA stations, the landfall, the Tategahana gauge and the
  Hoyasu levee breach. Every feature says where its position comes from and
  whether it is approximate.
  """

  alias TyphoonSaturday.Data.{Circuit, JmaBestTrack}

  @landfall_time ~U[2019-10-12 10:00:00Z]

  @doc "The FeatureCollection built from the raw inputs."
  @spec geojson(Path.t()) :: map()
  def geojson(raw) do
    {lng, lat} = raw |> Circuit.load() |> Circuit.centre()
    yokkaichi = station(raw, "stations_pref53_mie.html", "47684")
    hakone = station(raw, "stations_pref46_kanagawa.html", "0390")

    jma =
      raw
      |> Path.join("jma/besttrack/bst_1919_hagibis.txt")
      |> File.read!()
      |> JmaBestTrack.parse()

    landfall_fix = Enum.find(jma.records, & &1.landfall_indicator)
    {landfall_lng, landfall_lat} = interpolate(jma.records, @landfall_time)
    nagano = osm_nodes(raw, "osm/nagano_places.json")

    %{
      "type" => "FeatureCollection",
      "features" => [
        point(lng, lat, %{
          "id" => "suzuka_circuit",
          "name" => "Suzuka Circuit",
          "kind" => "circuit",
          "approximate" => false,
          "note" =>
            "Centre of the bounding box of OSM relation #{Circuit.relation_id()}, rounded to 4 decimals.",
          "source" => "© OpenStreetMap contributors, ODbL 1.0"
        }),
        point(yokkaichi.lng, yokkaichi.lat, %{
          "id" => "yokkaichi_station",
          "name" => "Yokkaichi weather station (JMA 47684)",
          "kind" => "weather_station",
          "elevation_m" => yokkaichi.elevation_m,
          "approximate" => false,
          "note" => "Position from the JMA station list, given to 0.1 arc-minute (about 0.2 km).",
          "source" => "Japan Meteorological Agency website, edited"
        }),
        point(hakone.lng, hakone.lat, %{
          "id" => "hakone_station",
          "name" => "Hakone AMeDAS station (JMA 0390)",
          "kind" => "weather_station",
          "elevation_m" => hakone.elevation_m,
          "approximate" => false,
          "note" => "Position from the JMA station list, given to 0.1 arc-minute (about 0.2 km).",
          "source" => "Japan Meteorological Agency website, edited"
        }),
        point(Float.round(landfall_lng, 4), Float.round(landfall_lat, 4), %{
          "id" => "landfall_izu",
          "name" => "Hagibis landfall, Izu Peninsula",
          "kind" => "landfall",
          "time" => DateTime.to_iso8601(@landfall_time),
          "approximate" => true,
          "note" =>
            "Approximate. JMA reports landfall on the Izu Peninsula shortly before 19:00 JST on " <>
              "12 October 2019. The point is the JMA best track interpolated linearly to 19:00 JST " <>
              "(10:00 UTC) between its 09 and 12 UTC fixes; best-track positions have 0.1 degree " <>
              "precision. The 09 UTC fix carries the landfall indicator.",
          "jma_landfall_indicator_fix" => [landfall_fix.lng, landfall_fix.lat],
          "source" => "Japan Meteorological Agency (RSMC Tokyo) best track data, edited"
        }),
        point(nagano["大字立ケ花"].lng, nagano["大字立ケ花"].lat, %{
          "id" => "tategahana_gauge",
          "name" => "Tategahana water-level gauge, Chikuma River",
          "kind" => "river_gauge",
          "approximate" => true,
          "note" =>
            "Approximate: the OSM node of the Tategahana district of Nakano (place=quarter), " <>
              "about a kilometre or less from the gauge. No public source with the gauge's " <>
              "coordinates was used.",
          "osm_node" => nagano["大字立ケ花"].id,
          "source" => "© OpenStreetMap contributors, ODbL 1.0"
        }),
        point(nagano["大字穂保"].lng, nagano["大字穂保"].lat, %{
          "id" => "hoyasu_levee_breach",
          "name" => "Chikuma River levee breach, Hoyasu (Nagano)",
          "kind" => "levee_breach",
          "approximate" => true,
          "note" =>
            "Approximate: the OSM node of the Hoyasu district of Nagano (place=quarter). The " <>
              "breach was in the left-bank levee of the Chikuma River at about kilometre 57.5 " <>
              "(MLIT), at the eastern edge of the district.",
          "osm_node" => nagano["大字穂保"].id,
          "source" => "© OpenStreetMap contributors, ODbL 1.0"
        })
      ]
    }
  end

  @doc "A JMA station's position from a saved station-list page (`viewPoint(...)` calls)."
  @spec station(Path.t(), String.t(), String.t()) :: %{
          lng: float(),
          lat: float(),
          elevation_m: float()
        }
  def station(raw, file, block_no) do
    html = raw |> Path.join(Path.join("jma/amedas", file)) |> File.read!()

    [lat_d, lat_m, lng_d, lng_m, elevation] =
      Regex.run(
        ~r/viewPoint\('[as]','#{block_no}','[^']*','[^']*','(\d+)','([\d.]+)','(\d+)','([\d.]+)','([\d.]+)'/,
        html,
        capture: :all_but_first
      )

    %{
      lat: Float.round(String.to_integer(lat_d) + String.to_float(lat_m) / 60, 6),
      lng: Float.round(String.to_integer(lng_d) + String.to_float(lng_m) / 60, 6),
      elevation_m: elevation |> Float.parse() |> elem(0)
    }
  end

  defp interpolate(records, time) do
    [a, b] =
      records
      |> Enum.chunk_every(2, 1, :discard)
      |> Enum.find(fn [a, b] ->
        not DateTime.after?(a.time, time) and DateTime.after?(b.time, time)
      end)

    f = DateTime.diff(time, a.time) / DateTime.diff(b.time, a.time)
    {a.lng + f * (b.lng - a.lng), a.lat + f * (b.lat - a.lat)}
  end

  defp osm_nodes(raw, file) do
    for %{"type" => "node", "tags" => %{"name" => name}} = node <-
          raw |> Path.join(file) |> File.read!() |> Jason.decode!() |> Map.fetch!("elements"),
        into: %{} do
      {name, %{id: node["id"], lng: node["lon"], lat: node["lat"]}}
    end
  end

  defp point(lng, lat, properties) do
    %{
      "type" => "Feature",
      "properties" => properties,
      "geometry" => %{"type" => "Point", "coordinates" => [lng, lat]}
    }
  end
end

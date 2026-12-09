defmodule TyphoonSaturday.Data.Build do
  @moduledoc """
  Builds the prepared data files from the raw inputs in `data/raw`.

  Every output is one JSON file. A file whose item names a `field_type` holds
  exactly the stored value of that headless CMS field plugin; the others
  (labels, timeline) are plain inputs for editors. `manifest.json` describes
  each file: field type, sources, licence and credit, and whether the data is
  `edited` (reformatted from the source), `derived` (computed from it) or
  `reconstructed` (modelled). The build is pure and deterministic: the same
  raw files always give the same bytes.
  """

  alias TyphoonSaturday.Data.{
    Circuit,
    ClosestApproach,
    JmaBestTrack,
    Json,
    LapModel,
    Jtwc,
    Places,
    Sources,
    StormTrack,
    Timeline,
    TimeSeries
  }

  @type item :: %{
          file: String.t(),
          field_type: String.t() | nil,
          kind: String.t(),
          title: String.t(),
          sources: [String.t()],
          notes: [String.t()],
          extra: map(),
          value: term()
        }

  @doc "Every output item built from `raw_dir`."
  @spec items(Path.t()) :: [item()]
  def items(raw_dir) do
    storm_items(raw_dir) ++
      TimeSeries.items(raw_dir) ++
      geometry_items(raw_dir) ++
      lap_items(raw_dir) ++ timeline_items(raw_dir)
  end

  @doc "Every output file as `{name, content}`, the manifest last."
  @spec render(Path.t()) :: [{String.t(), String.t()}]
  def render(raw_dir) do
    items = items(raw_dir)
    files = Enum.map(items, &{&1.file, Json.encode!(&1.value)})
    files ++ [{"manifest.json", Json.encode!(manifest(items, files, estimates(raw_dir)))}]
  end

  @doc "Renders and writes every file to `out_dir`; returns `{name, bytes}` per file."
  @spec write!(Path.t(), Path.t()) :: [{String.t(), non_neg_integer()}]
  def write!(raw_dir, out_dir) do
    File.mkdir_p!(out_dir)

    for {file, content} <- render(raw_dir) do
      File.write!(Path.join(out_dir, file), content)
      {file, byte_size(content)}
    end
  end

  # -- storm --------------------------------------------------------------------

  defp storm_items(raw) do
    fixes = raw |> Path.join("jtwc/bwp202019.dat") |> File.read!() |> Jtwc.parse()

    jma =
      raw
      |> Path.join("jma/besttrack/bst_1919_hagibis.txt")
      |> File.read!()
      |> JmaBestTrack.parse()

    [
      %{
        file: "hagibis_track_jtwc.json",
        field_type: "storm-track-field",
        kind: "edited",
        title: "Typhoon Hagibis best track (JTWC, 1-minute winds)",
        sources: ["jtwc"],
        notes: [
          "All #{length(fixes)} b-deck fixes, including the off-synoptic 10 UTC 7 Oct and " <>
            "04 UTC 9 Oct fixes. Times UTC.",
          "The field has no typhoon status: JTWC TY and ST (super typhoon) are stored as HU; " <>
            "the original codes are listed in agency_classification.",
          "Cross-checked against the JTWC (USA_*) columns of IBTrACS v04r01 at every fix."
        ],
        extra: %{
          "agency_classification" => StormTrack.agency_classification(fixes),
          "checked_against" => ["ibtracs"]
        },
        value: StormTrack.from_jtwc(fixes)
      },
      %{
        file: "hagibis_jma_labels.json",
        field_type: nil,
        kind: "edited",
        title: "Typhoon Hagibis milestones from the JMA best track (10-minute winds), for labels",
        sources: ["jma_besttrack", "jma_report"],
        notes: [
          "Not a plugin value. JMA 10-minute winds must not be mixed with the JTWC 1-minute series."
        ],
        extra: %{},
        value: StormTrack.jma_labels(jma)
      }
    ]
  end

  # -- geometry -----------------------------------------------------------------

  defp geometry_items(raw) do
    [
      %{
        file: "suzuka_circuit.geojson",
        field_type: "geojson-field",
        kind: "derived",
        title: "Suzuka circuit centreline (one closed lap) and pit lane",
        sources: ["osm"],
        notes: [
          "Centreline stitched from the 40 oneway track ways of OSM relation 284570 in driving " <>
            "direction; coordinates are OSM vertices, plus the inserted start/finish point.",
          "Start/finish is approximate (OSM has no control-line element): the point of the main " <>
            "straight nearest to the centroid of the OSM Pit Building."
        ],
        extra: %{},
        value: raw |> Circuit.load() |> Circuit.geojson()
      },
      %{
        file: "places.geojson",
        field_type: "geojson-field",
        kind: "derived",
        title: "Story places: circuit, JMA stations, landfall, Tategahana gauge, Hoyasu breach",
        sources: ["osm", "jma_stations", "jma_besttrack", "jma_report", "mlit_chikuma"],
        notes: [
          "Each feature's properties say where its position comes from; landfall, Tategahana " <>
            "and Hoyasu are approximate."
        ],
        extra: %{},
        value: Places.geojson(raw)
      }
    ]
  end

  # -- lap trace ----------------------------------------------------------------

  @lap_time_s 87.064
  @notice "Illustrative reconstruction, not official telemetry"

  defp lap_items(raw) do
    osm = Circuit.load(raw)
    lap = Circuit.lap(osm)
    origin = Circuit.centre(osm)
    model = LapModel.reconstruct(lap.points, origin, @lap_time_s)

    [
      %{
        file: "suzuka_lap_trace.json",
        field_type: "lap-trace-field",
        kind: "reconstructed",
        title: "A 1:27.064 lap of Suzuka (illustrative reconstruction)",
        sources: ["osm"],
        notes: [
          @notice <>
            ". The only real figure used is the lap time, 1:27.064, the pole time " <>
            "set in qualifying on 13 October 2019; speeds, inputs and gears come from a simple " <>
            "model along the OSM centreline, not from any car.",
          "Quasi-steady point-mass model: curvature of the smoothed centreline, a lateral grip " <>
            "limit with downforce, forward (power and drag) and backward (braking) passes, a " <>
            "top-speed cap; the grip scale is bisected until the lap integrates to 87.064 s.",
          "x/z follow the centreline, not a racing line. Map them back to longitude and " <>
            "latitude with the projection below (the inverse is exact)."
        ],
        extra: %{
          "notice" => @notice,
          "lap_time_s" => @lap_time_s,
          "model_lap_time_s" => Float.round(model.lap_time_s, 6),
          "grip_scale" => Float.round(model.grip_scale, 6),
          "model_parameters" => LapModel.parameters(),
          "speed_range_ms" => [
            Float.round(model.min_speed_ms, 2),
            Float.round(model.top_speed_ms, 2)
          ],
          "projection" => %{
            "origin_lnglat" => Tuple.to_list(origin),
            "rotation_deg" => 0,
            "axes" =>
              "Metres, x east, z south, y up (right-handed, Y-up scene); origin at the circuit " <>
                "centre. Rotation turns x counter-clockwise from east (seen from above).",
            "method" =>
              "Local tangent plane: east = dlng * (N cos lat0), north = dlat * M, with the WGS 84 " <>
                "prime-vertical (N) and meridional (M) radii at the origin latitude; z = -north. " <>
                "Inverse: lng = lng0 + x / (N cos lat0), lat = lat0 - z / M (in radians).",
            "inverse" => "TyphoonSaturday.Data.Geo.to_lnglat/2"
          },
          "conventions" => %{
            "t" => "milliseconds from the start/finish line",
            "s" => "metres along the centreline from the start/finish line",
            "yaw" => "radians about +y in (-pi, pi]; 0 faces north (-z), +pi/2 faces west (-x)",
            "v" => "metres per second",
            "thr_brk" => "0..1, never both above zero",
            "steer" =>
              "-1..1, positive steers right; curvature times a 3.6 m wheelbase over 0.4 rad",
            "gear" => "1..8 from fixed upshift speeds"
          }
        },
        value: model.value
      }
    ]
  end

  # -- timeline -----------------------------------------------------------------

  defp timeline_items(raw) do
    timeline = Timeline.build(raw)

    [
      %{
        file: "timeline.json",
        field_type: "fuzzy-date-field",
        kind: "edited",
        title: "Story timeline, 1958-2024",
        sources: timeline["sources"] |> Map.keys() |> Enum.sort(),
        notes: [
          "Not one plugin value: each event's date is a fuzzy-date field value (value_path).",
          "date_check gives the precision to which the listed sources confirm each date. The " <>
            "1959 proposal and the 1962 design are from the story research, unconfirmed here; " <>
            "for the completion only the month is confirmed (September 1962).",
          "The Kanogawa and Isewan dates and tolls are read from the JMA pages in data/raw; " <>
            "the F1 dates were checked against the formula1.com results pages."
        ],
        extra: %{"value_path" => "events[].date"},
        value: timeline
      }
    ]
  end

  # -- estimates ----------------------------------------------------------------

  defp estimates(raw) do
    osm = Circuit.load(raw)
    centre = Circuit.centre(osm)
    jtwc = raw |> Path.join("jtwc/bwp202019.dat") |> File.read!() |> Jtwc.parse()

    jma =
      raw
      |> Path.join("jma/besttrack/bst_1919_hagibis.txt")
      |> File.read!()
      |> JmaBestTrack.parse()

    %{
      "closest_approach" => %{
        "description" =>
          "Estimate: closest approach of the centre of Typhoon Hagibis to the Suzuka circuit " <>
            "centre on 12 October 2019.",
        "point" => Tuple.to_list(centre),
        "method" =>
          "Best-track positions interpolated linearly in latitude and longitude, sampled every " <>
            "minute; great-circle distance on a sphere of radius 6371.0088 km.",
        "precision" =>
          "Best-track positions are given to 0.1 degree (about 11 km) and the minimum is flat, " <>
            "so the distance is good to about 10 km and the time to about half an hour.",
        "jtwc" => approach(Enum.map(jtwc, &{&1.time, &1.lng, &1.lat}), centre),
        "jma" => approach(Enum.map(jma.records, &{&1.time, &1.lng, &1.lat}), centre)
      }
    }
  end

  defp approach(track, point) do
    nearest = ClosestApproach.estimate(track, point)
    {from, to} = ClosestApproach.window(track, point, 1.0)
    {lng, lat} = nearest.position

    %{
      "distance_km" => round(nearest.distance_km),
      "time_utc" => DateTime.to_iso8601(nearest.time),
      "time_jst" => jst(nearest.time),
      "position" => [Float.round(lng, 4), Float.round(lat, 4)],
      "within_1_km_utc" => [DateTime.to_iso8601(from), DateTime.to_iso8601(to)]
    }
  end

  defp jst(time) do
    local = time |> DateTime.to_naive() |> NaiveDateTime.add(9, :hour)
    NaiveDateTime.to_iso8601(local) <> "+09:00"
  end

  # -- manifest -----------------------------------------------------------------

  defp manifest(items, files, estimates) do
    sizes = Map.new(files, fn {file, content} -> {file, byte_size(content)} end)

    %{
      "about" =>
        "Prepared data for the story \"The Weekend the Typhoon Took Saturday\". " <>
          "Generated by `mix data.build` from data/raw; do not edit by hand.",
      "estimates" => estimates,
      "sources" =>
        items
        |> Enum.flat_map(&(&1.sources ++ Map.get(&1.extra, "checked_against", [])))
        |> Enum.uniq()
        |> Sources.take(),
      "items" =>
        Enum.map(items, fn item ->
          Map.merge(item.extra, %{
            "file" => item.file,
            "field_type" => item.field_type,
            "kind" => item.kind,
            "title" => item.title,
            "sources" => item.sources,
            "credit" => Sources.credit(item.sources),
            "notes" => item.notes,
            "bytes" => Map.fetch!(sizes, item.file)
          })
        end)
    }
  end
end

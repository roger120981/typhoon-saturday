defmodule TyphoonSaturday.CMS.Seed do
  @moduledoc """
  Everything the loader puts in the CMS, as `TyphoonSaturday.CMS.Entry`
  structs in load order.

  The editorial content (story text, chapter copy, accents, cameras, which
  datasets each chapter shows, shots and disruption ratings) comes from
  `priv/cms/seed/story.json`. The datasets come from the prepared files in
  `data/out`, described by `data/out/manifest.json`, and the chapters'
  narration from `data/narration/cues.json`. Paths are relative to the
  project root, so this runs from the source tree (mix tasks, tests), not
  from a release.
  """

  alias TyphoonSaturday.CMS.Entry
  alias TyphoonSaturday.CMS.Model
  alias TyphoonSaturday.CMS.Transcript

  @seed_file "priv/cms/seed/story.json"
  @data_dir "data/out"
  @cues_file "data/narration/cues.json"
  @audio_path "/audio/narration/"

  @lap_notice "Illustrative reconstruction, not official telemetry."

  # Labels kept next to a storm track (not plugin values of their own).
  @milestones %{"hagibis_track_jtwc" => "hagibis_jma_labels.json"}

  @type_of_plugin %{
    "storm-track-field" => "storm_track",
    "time-series-field" => "series",
    "geojson-field" => "map_layer",
    "lap-trace-field" => "lap"
  }

  @doc "Reads the seed, the prepared data and the cues under `root` (default: cwd)."
  @spec entries(keyword()) :: [Entry.t()]
  def entries(opts \\ []) do
    root = Keyword.get(opts, :root, File.cwd!())
    read = fn path -> root |> Path.join(path) |> File.read!() |> Jason.decode!() end

    build(read.(@seed_file), &read.(Path.join(@data_dir, &1)), read.(@cues_file))
  end

  @doc """
  Builds the entries from the decoded seed, a function reading a prepared
  data file by name, and the decoded cues.
  """
  @spec build(map(), (String.t() -> term()), map()) :: [Entry.t()]
  def build(seed, read_data, cues) do
    manifest = read_data.("manifest.json")

    entries =
      datasets(manifest, read_data) ++
        [closest_approach(manifest["estimates"]["closest_approach"])] ++
        shots(seed["shots"]) ++
        events(manifest, read_data, seed["timeline"]["disruption"]) ++
        chapters(seed["chapters"], cues) ++
        [story(seed["story"])]

    entries
    |> Enum.map(&compact/1)
    |> Enum.map(&Entry.with_hash/1)
    |> Enum.sort_by(&type_index/1)
  end

  # -- datasets ---------------------------------------------------------------

  defp datasets(manifest, read_data) do
    for item <- manifest["items"], type = @type_of_plugin[item["field_type"]], type != nil do
      dataset(type, item, read_data.(item["file"]), read_data)
    end
  end

  defp dataset(type, item, value, read_data) do
    key = item["file"] |> Path.rootname()

    common = %{
      "key" => key,
      "title" => item["title"],
      "credit" => item["credit"],
      "provenance" => item["kind"],
      "notes" => item["notes"]
    }

    data =
      case type do
        "storm_track" ->
          Map.merge(common, %{
            "agency_classification" => item["agency_classification"],
            "milestones" => if(file = @milestones[key], do: read_data.(file)),
            "track" => value
          })

        "series" ->
          Map.merge(common, %{"thresholds" => item["thresholds_m"], "series" => value})

        "map_layer" ->
          Map.put(common, "geojson", value)

        "lap" ->
          Map.merge(common, %{
            "notice" => @lap_notice,
            "lap_time_s" => item["lap_time_s"],
            "conventions" => item["conventions"],
            "trace" => value
          })
      end

    %Entry{type: type, key: key, data: data}
  end

  # The manifest's estimate of the storm's closest approach, as a map layer:
  # the circuit, each agency's position at the minimum and a line to it.
  defp closest_approach(estimate) do
    circuit = estimate["point"]

    agency_features =
      for {agency, name} <- [{"jtwc", "JTWC"}, {"jma", "JMA"}] do
        a = estimate[agency]

        properties = %{
          "agency" => name,
          "distance_km" => a["distance_km"],
          "time_utc" => a["time_utc"],
          "time_jst" => a["time_jst"],
          "estimate" => true
        }

        [
          feature("Point", a["position"], Map.put(properties, "id", agency)),
          feature(
            "LineString",
            [circuit, a["position"]],
            Map.put(properties, "id", agency <> "_line")
          )
        ]
      end

    geojson = %{
      "type" => "FeatureCollection",
      "features" => [
        feature("Point", circuit, %{"id" => "circuit", "name" => "Suzuka Circuit"})
        | List.flatten(agency_features)
      ]
    }

    %Entry{
      type: "map_layer",
      key: "closest_approach",
      data: %{
        "key" => "closest_approach",
        "title" => "Closest approach of Hagibis to Suzuka (estimate)",
        "credit" =>
          "Joint Typhoon Warning Center (JTWC) best track; Source: Japan Meteorological Agency (RSMC Tokyo) best track data, edited",
        "provenance" => "derived",
        "notes" => [estimate["description"], estimate["method"], estimate["precision"]],
        "geojson" => geojson
      }
    }
  end

  defp feature(type, coordinates, properties) do
    %{
      "type" => "Feature",
      "geometry" => %{"type" => type, "coordinates" => coordinates},
      "properties" => properties
    }
  end

  # -- editorial ----------------------------------------------------------------

  defp shots(shots) do
    for shot <- shots do
      %Entry{
        type: "shot",
        key: shot["key"],
        data: Map.take(shot, ~w(key position title note shot))
      }
    end
  end

  defp events(manifest, read_data, disruption) do
    item = Enum.find(manifest["items"], &(&1["field_type"] == "fuzzy-date-field"))

    for event <- read_data.(item["file"])["events"] do
      rating =
        Map.get(disruption, event["id"]) ||
          raise ArgumentError, "the seed has no disruption rating for #{event["id"]}"

      %Entry{
        type: "timeline_event",
        key: event["id"],
        data: %{
          "key" => event["id"],
          "date" => event["date"],
          "title" => event["title"],
          "text" => event["description"],
          "disruption" => rating,
          "date_check" => event["date_check"],
          "sources" => event["sources"]
        }
      }
    end
  end

  defp chapters(chapters, cues) do
    for chapter <- chapters do
      file = chapter["narration"]

      chapter_cues =
        Map.get(cues, file) || raise ArgumentError, "no narration cues for #{file}"

      relations =
        Map.new(Model.relation_fields("chapter"), &{&1.name, Map.get(chapter, &1.name, [])})

      %Entry{
        type: "chapter",
        key: chapter["key"],
        data: %{
          "key" => chapter["key"],
          "position" => chapter["position"],
          "title" => chapter["title"],
          "body" => Enum.join(chapter["body"], "\n\n"),
          "accent" => chapter["accent"],
          "camera" => chapter["camera"],
          "narration" => Transcript.from_cues(chapter_cues, @audio_path <> file)
        },
        relations: relations
      }
    end
  end

  defp story(story) do
    %Entry{
      type: "story",
      key: story["key"],
      data: Map.take(story, ~w(key title dek byline notices credits))
    }
  end

  # -- helpers ------------------------------------------------------------------

  defp compact(%Entry{data: data} = entry) do
    %{entry | data: data |> Enum.reject(fn {_k, v} -> is_nil(v) end) |> Map.new()}
  end

  defp type_index(%Entry{type: type}), do: Enum.find_index(Model.api_ids(), &(&1 == type))
end

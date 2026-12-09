defmodule TyphoonSaturday.CMS.Model do
  @moduledoc """
  The story's content model in the headless CMS: eight content types and
  their fields, in the order the loader fills them (datasets before the
  chapters that point at them). `docs/content-model.md` describes it.

  Every type has a required, unique `key` the loader finds entries by, and a
  `seed_hash` it uses to skip entries that did not change. Plugin field types
  are the plugins' names, so the model only works on a CMS where those ten
  plugins are installed and enabled. Measured values stay in the units of
  their sources (metric/SI; knots and hPa inside the storm-track value).
  """

  @key %{
    name: "key",
    type: "string",
    required: true,
    unique: true,
    description: "Stable identifier the loader finds this entry by. Do not change."
  }
  @seed_hash %{
    name: "seed_hash",
    type: "string",
    description: "Set by the loader: SHA-256 of the seeded values. Leave as is."
  }
  @title %{name: "title", type: "string", required: true}
  @credit %{name: "credit", type: "string", description: "Required credit line of the source."}
  @provenance %{
    name: "provenance",
    type: "enumeration",
    config: %{"options" => ["edited", "derived", "reconstructed"]},
    description:
      "edited: reformatted from the source; derived: computed from it; reconstructed: modelled."
  }
  @notes %{name: "notes", type: "json", description: "List of notes about the data, as text."}

  @types [
    %{
      api_id: "storm_track",
      name: "Storm track",
      plural: "Storm tracks",
      description: "A best track of the storm.",
      fields: [
        @key,
        @title,
        @credit,
        @provenance,
        @notes,
        %{
          name: "agency_classification",
          type: "json",
          description: "The agency's own status codes per fix (the field stores TY and ST as HU)."
        },
        %{
          name: "milestones",
          type: "json",
          description:
            "JMA best-track milestones (10-minute winds), for labels only; never plotted with the track's 1-minute winds."
        },
        %{
          name: "track",
          type: "storm-track-field",
          required: true,
          config: %{"max_fixes" => 1000}
        },
        @seed_hash
      ]
    },
    %{
      api_id: "series",
      name: "Series",
      plural: "Series",
      description: "One measured time series (UTC times, metric units).",
      fields: [
        @key,
        @title,
        @credit,
        @provenance,
        @notes,
        %{
          name: "thresholds",
          type: "json",
          description: "Reference levels for the series: [{label, value_m, pdf_page}]."
        },
        %{
          name: "series",
          type: "time-series-field",
          required: true,
          config: %{"max_points" => 20_000}
        },
        @seed_hash
      ]
    },
    %{
      api_id: "map_layer",
      name: "Map layer",
      plural: "Map layers",
      description: "A GeoJSON layer drawn on the story's map.",
      fields: [
        @key,
        @title,
        @credit,
        @provenance,
        @notes,
        %{
          name: "geojson",
          type: "geojson-field",
          required: true,
          config: %{"allowed_geometry_types" => ["Point", "LineString"], "max_features" => 50}
        },
        @seed_hash
      ]
    },
    %{
      api_id: "lap",
      name: "Lap",
      plural: "Laps",
      description: "A lap trace in the circuit's local metre frame.",
      fields: [
        @key,
        @title,
        %{
          name: "notice",
          type: "string",
          required: true,
          description: "What the lap is, shown wherever it is drawn."
        },
        %{name: "lap_time_s", type: "number", config: %{"min" => 0}, description: "Seconds."},
        @credit,
        @provenance,
        @notes,
        %{
          name: "conventions",
          type: "json",
          description: "Units and axes of the trace's columns."
        },
        %{
          name: "trace",
          type: "lap-trace-field",
          required: true,
          config: %{"max_samples" => 12_000}
        },
        @seed_hash
      ]
    },
    %{
      api_id: "shot",
      name: "Shot",
      plural: "Shots",
      description:
        "An editorial 3D camera shot around the circuit, in the lap's local frame (metres; x east, y up, z south).",
      fields: [
        @key,
        %{name: "position", type: "number", required: true, config: %{"min" => 1, "max" => 99}},
        @title,
        %{name: "note", type: "text"},
        %{
          name: "shot",
          type: "scene-shot-field",
          required: true,
          config: %{
            "default_fov" => 40,
            "bounds" => %{"min" => [-1500, 0, -1500], "max" => [1500, 1000, 1500]}
          }
        },
        @seed_hash
      ]
    },
    %{
      api_id: "timeline_event",
      name: "Timeline event",
      plural: "Timeline events",
      description: "A dated event of the story's timeline.",
      fields: [
        @key,
        %{
          name: "date",
          type: "fuzzy-date-field",
          required: true,
          config: %{"allowed_precisions" => ["day", "month", "year"]}
        },
        @title,
        %{name: "text", type: "text", required: true},
        %{
          name: "disruption",
          type: "rating_field",
          config: %{"max_rating" => 5, "allow_half_stars" => false},
          description:
            "Editorial 1-5 rating of the disruption to the race weekend; 0 where it does not apply. Never a casualty measure."
        },
        %{
          name: "date_check",
          type: "enumeration",
          config: %{"options" => ["day", "month", "year", "none"]},
          description: "Precision to which the listed sources confirm the date."
        },
        %{
          name: "sources",
          type: "json",
          description: "Ids of the sources in data/out/manifest.json."
        },
        @seed_hash
      ]
    },
    %{
      api_id: "chapter",
      name: "Chapter",
      plural: "Chapters",
      description: "A chapter of the story, in reading order.",
      fields: [
        %{@key | description: "URL slug of the chapter; also its HTML id. Do not change."},
        %{name: "position", type: "number", required: true, config: %{"min" => 1, "max" => 99}},
        @title,
        %{
          name: "body",
          type: "text",
          required: true,
          description: "Plain text; paragraphs separated by a blank line."
        },
        %{
          name: "accent",
          type: "color_picker",
          required: true,
          config: %{"format" => "hex", "allow_alpha" => false, "default_color" => "#1c3554"}
        },
        %{
          name: "camera",
          type: "map-camera-field",
          required: true,
          config: %{
            "default_center" => [137.5, 36.5],
            "default_zoom" => 4.6,
            "prefill_new_entries" => false
          }
        },
        %{name: "narration", type: "transcript-field", config: %{"max_segments" => 200}},
        %{
          name: "storm_tracks",
          type: "relation",
          target: "storm_track",
          cardinality: "many_to_many",
          description: "Entries of storm_track shown with this chapter."
        },
        %{
          name: "series",
          type: "relation",
          target: "series",
          cardinality: "many_to_many",
          description: "Entries of series shown with this chapter."
        },
        %{
          name: "map_layers",
          type: "relation",
          target: "map_layer",
          cardinality: "many_to_many",
          description: "Entries of map_layer shown with this chapter."
        },
        %{
          name: "lap",
          type: "relation",
          target: "lap",
          cardinality: "many_to_one",
          description: "Entries of lap shown with this chapter."
        },
        %{
          name: "shots",
          type: "relation",
          target: "shot",
          cardinality: "many_to_many",
          description: "Entries of shot shown with this chapter."
        },
        %{
          name: "events",
          type: "relation",
          target: "timeline_event",
          cardinality: "many_to_many",
          description: "Entries of timeline_event shown with this chapter."
        },
        @seed_hash
      ]
    },
    %{
      api_id: "story",
      name: "Story",
      plural: "Stories",
      description: "The story itself: one entry with key \"story\".",
      fields: [
        @key,
        @title,
        %{name: "dek", type: "text", required: true},
        %{name: "byline", type: "string"},
        %{name: "notices", type: "json", description: "List of notices shown with the story."},
        %{name: "credits", type: "json", description: "List of {name, credit, licence, url}."},
        @seed_hash
      ]
    }
  ]

  @field_defaults %{
    required: false,
    unique: false,
    config: %{},
    description: nil,
    target: nil,
    cardinality: nil
  }

  @doc "The content types' api ids, in load order."
  @spec api_ids() :: [String.t()]
  def api_ids, do: Enum.map(@types, & &1.api_id)

  @doc "The fields of a content type, with every attribute filled in."
  @spec fields(String.t()) :: [map()]
  def fields(api_id), do: api_id |> type!() |> Map.fetch!(:fields) |> Enum.map(&field_spec/1)

  @doc "One field of a content type, or nil."
  @spec field(String.t(), String.t()) :: map() | nil
  def field(api_id, name), do: Enum.find(fields(api_id), &(&1.name == name))

  @doc "The relation fields of a content type."
  @spec relation_fields(String.t()) :: [map()]
  def relation_fields(api_id), do: Enum.filter(fields(api_id), &(&1.type == "relation"))

  @doc "Body of `POST /api/v1/content-types` for a type."
  @spec type_body(String.t()) :: map()
  def type_body(api_id) do
    type = type!(api_id)

    %{
      "name" => type.name,
      "api_id" => type.api_id,
      "singular" => type.name,
      "plural" => type.plural,
      "description" => type.description
    }
  end

  @doc """
  Body of `POST /api/v1/content-types/:api_id/fields` for a field. Relation
  fields need the CMS ids of their target types, from `type_ids`
  (`%{api_id => id}`).
  """
  @spec field_body(map(), %{String.t() => String.t()}) :: map()
  def field_body(%{type: "relation"} = field, type_ids) do
    field
    |> base_body()
    |> Map.put("config", %{
      "targetContentTypeId" => Map.fetch!(type_ids, field.target),
      "relationType" => field.cardinality,
      "displayField" => "title"
    })
  end

  def field_body(field, _type_ids), do: base_body(field)

  defp base_body(field) do
    %{
      "name" => field.name,
      "field_type" => field.type,
      "required" => field.required,
      "unique" => field.unique,
      "config" => field.config,
      "description" => field.description
    }
  end

  defp field_spec(field), do: Map.merge(@field_defaults, field)

  defp type!(api_id) do
    Enum.find(@types, &(&1.api_id == api_id)) ||
      raise ArgumentError, "unknown content type #{inspect(api_id)}"
  end
end

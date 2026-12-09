defmodule TyphoonSaturdayWeb.ChartStyle do
  @moduledoc """
  The basemap as a night map: a MapLibre style over OpenFreeMap's
  OpenMapTiles vector tiles (no key needed).

  Dark warm land and a darker sea, so the storm's track and rings, drawn
  over it in light (`assets/js/chart`), lead. The coast is a faint line,
  lakes and rivers a cooler one, frontiers and prefectures dotted, roads
  only close in and dimmer still. Labels are few, in Latin script, in IBM
  Plex Mono capitals from `/fonts`: the style's `font-faces` hands MapLibre
  the font file itself, so no glyph server is needed. Every label reads at
  4.5:1 or better on land and on sea.

  The tiles' TileJSON carries OpenFreeMap's attribution ("OpenFreeMap
  © OpenMapTiles Data from OpenStreetMap"). The page letters it at the
  map's foot, where no note covers it, rather than in a control on the map.
  """

  alias TyphoonSaturdayWeb.Endpoint

  @land "#161513"
  @water "#090a0c"
  @coast "#5a564f"
  # Lakes, rivers and their shores: a cooler line than the coast.
  @fresh "#2e3b47"
  @road "#34332f"
  @border "#46433d"
  # Lettering: 4.9:1 on land; the sea's names 6.3:1 on water.
  @label "#8a8378"
  @sea_label "#7f93a8"

  @font "IBM Plex Mono"

  @latin_name ["coalesce", ["get", "name_en"], ["get", "name:latin"]]
  @has_latin_name ["any", ["has", "name_en"], ["has", "name:latin"]]

  @doc "The style, as MapLibre takes it."
  @spec style() :: map()
  def style do
    %{
      "version" => 8,
      "name" => "Night map",
      "sources" => %{
        "openmaptiles" => %{"type" => "vector", "url" => "https://tiles.openfreemap.org/planet"}
      },
      # At the stylesheet's URL (digested in a release), so the face is
      # fetched once.
      "font-faces" => %{@font => Endpoint.static_path("/fonts/ibm-plex-mono.woff2")},
      "layers" => base() ++ roads() ++ lines() ++ labels()
    }
  end

  defp base do
    [
      %{"id" => "land", "type" => "background", "paint" => %{"background-color" => @land}},
      %{
        "id" => "water",
        "type" => "fill",
        "source" => "openmaptiles",
        "source-layer" => "water",
        "filter" => ["!=", ["get", "brunnel"], "tunnel"],
        "paint" => %{"fill-color" => @water, "fill-antialias" => false}
      },
      # Lakes and ponds outlined in the rivers' cooler line, so that close
      # in they do not outweigh what is drawn over the map.
      %{
        "id" => "shores",
        "type" => "line",
        "source" => "openmaptiles",
        "source-layer" => "water",
        "minzoom" => 6,
        "filter" => [
          "all",
          ["!=", ["get", "class"], "ocean"],
          ["!=", ["get", "brunnel"], "tunnel"]
        ],
        "layout" => %{"line-join" => "round"},
        "paint" => %{"line-color" => @fresh, "line-width" => 0.6}
      },
      %{
        "id" => "coastline",
        "type" => "line",
        "source" => "openmaptiles",
        "source-layer" => "water",
        "filter" => [
          "all",
          ["==", ["get", "class"], "ocean"],
          ["!=", ["get", "brunnel"], "tunnel"]
        ],
        "layout" => %{"line-join" => "round"},
        "paint" => %{
          "line-color" => @coast,
          "line-width" => ["interpolate", ["linear"], ["zoom"], 2, 0.5, 8, 0.8, 14, 1.2]
        }
      }
    ]
  end

  # Roads only where they help find the circuit, and dimmer as the map
  # closes in, so that the circuit and the rivers lead.
  defp roads do
    opacity = ["interpolate", ["linear"], ["zoom"], 9, 0.8, 11, 0.55, 14, 0.35]

    road = fn id, classes, minzoom, width ->
      %{
        "id" => id,
        "type" => "line",
        "source" => "openmaptiles",
        "source-layer" => "transportation",
        "minzoom" => minzoom,
        "filter" => [
          "all",
          ["match", ["get", "class"], classes, true, false],
          ["!=", ["get", "brunnel"], "tunnel"]
        ],
        "layout" => %{"line-join" => "round", "line-cap" => "round"},
        "paint" => %{"line-color" => @road, "line-width" => width, "line-opacity" => opacity}
      }
    end

    [
      road.("roads-minor", ["minor", "service"], 14.5, 0.4),
      road.("roads-main", ["primary", "secondary", "tertiary"], 10, 0.6),
      road.("roads-motorway", ["motorway", "trunk"], 8, 0.9),
      road.("railways", ["rail"], 10, 0.5)
    ]
  end

  defp lines do
    [
      %{
        "id" => "rivers",
        "type" => "line",
        "source" => "openmaptiles",
        "source-layer" => "waterway",
        "minzoom" => 6,
        "filter" => ["==", ["get", "class"], "river"],
        "paint" => %{
          "line-color" => @fresh,
          "line-width" => ["interpolate", ["linear"], ["zoom"], 6, 0.5, 10, 1.1, 13, 2]
        }
      },
      %{
        "id" => "prefectures",
        "type" => "line",
        "source" => "openmaptiles",
        "source-layer" => "boundary",
        "minzoom" => 6.5,
        "filter" => ["all", ["==", ["get", "admin_level"], 4], ["!=", ["get", "maritime"], 1]],
        "paint" => %{"line-color" => @road, "line-width" => 0.6, "line-dasharray" => [1, 3]}
      },
      %{
        "id" => "frontiers",
        "type" => "line",
        "source" => "openmaptiles",
        "source-layer" => "boundary",
        "filter" => ["all", ["==", ["get", "admin_level"], 2], ["!=", ["get", "maritime"], 1]],
        "paint" => %{"line-color" => @border, "line-width" => 0.7, "line-dasharray" => [2, 2]}
      }
    ]
  end

  defp labels do
    city = fn id, minzoom, maxzoom, rank ->
      %{
        "id" => id,
        "type" => "symbol",
        "source" => "openmaptiles",
        "source-layer" => "place",
        "minzoom" => minzoom,
        "maxzoom" => maxzoom,
        "filter" => ["all", ["==", ["get", "class"], "city"], @has_latin_name, rank],
        "layout" => %{
          "text-field" => @latin_name,
          "text-font" => [@font],
          "text-transform" => "uppercase",
          "text-size" => ["interpolate", ["linear"], ["zoom"], 4, 10, 10, 11.5],
          "text-letter-spacing" => 0.1,
          "text-max-width" => 9,
          "text-padding" => 8
        },
        "paint" => %{"text-color" => @label, "text-halo-color" => @land, "text-halo-width" => 1.5}
      }
    end

    [
      %{
        "id" => "sea-names",
        "type" => "symbol",
        "source" => "openmaptiles",
        "source-layer" => "water_name",
        "filter" => [
          "all",
          ["match", ["get", "class"], ["ocean", "sea"], true, false],
          ["==", ["geometry-type"], "Point"],
          @has_latin_name
        ],
        "layout" => %{
          "text-field" => @latin_name,
          "text-font" => [@font],
          "text-transform" => "uppercase",
          "text-size" => ["interpolate", ["linear"], ["zoom"], 2, 10, 6, 11],
          "text-letter-spacing" => 0.28,
          "text-max-width" => 8
        },
        "paint" => %{
          "text-color" => @sea_label,
          "text-halo-color" => @water,
          "text-halo-width" => 1.5
        }
      },
      %{
        "id" => "countries",
        "type" => "symbol",
        "source" => "openmaptiles",
        "source-layer" => "place",
        "maxzoom" => 7,
        "filter" => ["all", ["==", ["get", "class"], "country"], @has_latin_name],
        "layout" => %{
          "text-field" => @latin_name,
          "text-font" => [@font],
          "text-transform" => "uppercase",
          "text-size" => ["interpolate", ["linear"], ["zoom"], 2, 10, 6, 12],
          "text-letter-spacing" => 0.32,
          "text-max-width" => 8
        },
        "paint" => %{"text-color" => @label, "text-halo-color" => @land, "text-halo-width" => 1.5}
      },
      # Capitals first, then the larger cities as the map closes in.
      city.("capitals", 4, 5.5, ["==", ["get", "capital"], 2]),
      city.("cities-major", 5.5, 7, ["<=", ["coalesce", ["get", "rank"], 99], 4]),
      city.("cities", 7, 24, ["<=", ["coalesce", ["get", "rank"], 99], 8]),
      %{
        "id" => "towns",
        "type" => "symbol",
        "source" => "openmaptiles",
        "source-layer" => "place",
        "minzoom" => 10.5,
        "filter" => [
          "all",
          ["match", ["get", "class"], ["town", "village"], true, false],
          @has_latin_name
        ],
        "layout" => %{
          "text-field" => @latin_name,
          "text-font" => [@font],
          "text-transform" => "uppercase",
          "text-size" => 10,
          "text-letter-spacing" => 0.08,
          "text-padding" => 12
        },
        "paint" => %{"text-color" => @label, "text-halo-color" => @land, "text-halo-width" => 1.5}
      }
    ]
  end
end

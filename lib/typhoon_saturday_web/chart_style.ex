defmodule TyphoonSaturdayWeb.ChartStyle do
  @moduledoc """
  The basemap as a printed weather chart: a MapLibre style over
  OpenFreeMap's OpenMapTiles vector tiles (no key needed).

  Paper land, water a shade cooler, the coast inked in deep blue with a fine
  inner fringe, rivers and frontiers in the same ink, roads only in pencil
  and only close in. Labels are few and in Latin script, lettered in Routed
  Gothic from `/fonts`: the style's `font-faces` hands MapLibre the font
  file itself, so no glyph server is needed. The graticule source starts
  empty; the browser rules it at a step that suits the scale
  (`assets/js/chart/graticule.js`).

  The tiles' TileJSON carries OpenFreeMap's attribution ("OpenFreeMap
  © OpenMapTiles Data from OpenStreetMap"). The page letters it in the
  chart's bottom margin, under the frame, where no note covers it, rather
  than in a control on the map.
  """

  alias TyphoonSaturdayWeb.Endpoint

  @paper "#e8edee"
  @water "#dde5e8"
  @ink "#1c3554"
  @pencil "#71808a"
  # Pencil darkened for lettering, so labels keep 4.5:1 on paper and water.
  @pencil_text "#56636f"

  @font "Routed Gothic"
  @font_italic "Routed Gothic Italic"

  @latin_name ["coalesce", ["get", "name_en"], ["get", "name:latin"]]
  @has_latin_name ["any", ["has", "name_en"], ["has", "name:latin"]]

  @doc "The palette the chart is drawn in, for the page's own drawings."
  def palette,
    do: %{paper: @paper, water: @water, ink: @ink, pencil: @pencil, pencil_text: @pencil_text}

  @doc "The style, as MapLibre takes it."
  @spec style() :: map()
  def style do
    %{
      "version" => 8,
      "name" => "Weather chart",
      "sources" => %{
        "openmaptiles" => %{"type" => "vector", "url" => "https://tiles.openfreemap.org/planet"},
        "graticule" => %{
          "type" => "geojson",
          "data" => %{"type" => "FeatureCollection", "features" => []}
        }
      },
      # At the stylesheet's URLs (digested in a release), so each face is
      # fetched once.
      "font-faces" => %{
        @font => Endpoint.static_path("/fonts/routed-gothic.woff2"),
        @font_italic => Endpoint.static_path("/fonts/routed-gothic-italic.woff2")
      },
      "layers" => base() ++ roads() ++ lines() ++ graticule() ++ labels()
    }
  end

  defp base do
    [
      %{"id" => "paper", "type" => "background", "paint" => %{"background-color" => @paper}},
      %{
        "id" => "water",
        "type" => "fill",
        "source" => "openmaptiles",
        "source-layer" => "water",
        "filter" => ["!=", ["get", "brunnel"], "tunnel"],
        "paint" => %{"fill-color" => @water, "fill-antialias" => false}
      },
      # A fine second line just inside the water, as a chart's coastal fringe.
      %{
        "id" => "coast-fringe",
        "type" => "line",
        "source" => "openmaptiles",
        "source-layer" => "water",
        "minzoom" => 3,
        "filter" => ["==", ["get", "class"], "ocean"],
        "layout" => %{"line-join" => "round"},
        "paint" => %{
          "line-color" => @ink,
          "line-opacity" => 0.35,
          "line-width" => 0.5,
          "line-offset" => ["interpolate", ["linear"], ["zoom"], 3, 2.5, 10, 4]
        }
      },
      # Lakes, ponds and rivers in pencil, so that close in they do not
      # outweigh what is drawn on the chart.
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
        "paint" => %{"line-color" => @pencil, "line-width" => 0.6}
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
          "line-color" => @ink,
          "line-width" => ["interpolate", ["linear"], ["zoom"], 2, 0.6, 8, 1, 14, 1.4]
        }
      }
    ]
  end

  # Pencil roads, only where they help find the circuit, and lighter as the
  # chart closes in, so that the circuit and the rivers lead.
  defp roads do
    opacity = ["interpolate", ["linear"], ["zoom"], 9, 0.8, 11, 0.5, 14, 0.32]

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
        "paint" => %{"line-color" => @pencil, "line-width" => width, "line-opacity" => opacity}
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
          "line-color" => @ink,
          "line-opacity" => 0.7,
          "line-width" => ["interpolate", ["linear"], ["zoom"], 6, 0.4, 10, 1, 13, 1.75]
        }
      },
      %{
        "id" => "prefectures",
        "type" => "line",
        "source" => "openmaptiles",
        "source-layer" => "boundary",
        "minzoom" => 6.5,
        "filter" => ["all", ["==", ["get", "admin_level"], 4], ["!=", ["get", "maritime"], 1]],
        "paint" => %{"line-color" => @pencil, "line-width" => 0.5, "line-dasharray" => [1, 3]}
      },
      %{
        "id" => "frontiers",
        "type" => "line",
        "source" => "openmaptiles",
        "source-layer" => "boundary",
        "filter" => ["all", ["==", ["get", "admin_level"], 2], ["!=", ["get", "maritime"], 1]],
        "paint" => %{
          "line-color" => @ink,
          "line-opacity" => 0.7,
          "line-width" => 0.6,
          "line-dasharray" => [6, 2, 1, 2]
        }
      }
    ]
  end

  defp graticule do
    [
      %{
        "id" => "graticule",
        "type" => "line",
        "source" => "graticule",
        "paint" => %{
          "line-color" => @ink,
          "line-opacity" => ["case", ["get", "major"], 0.42, 0.22],
          "line-width" => ["case", ["get", "major"], 0.7, 0.5]
        }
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
          "text-size" => ["interpolate", ["linear"], ["zoom"], 4, 11, 10, 14],
          "text-letter-spacing" => 0.04,
          "text-max-width" => 8,
          "text-padding" => 8
        },
        "paint" => %{"text-color" => @ink, "text-halo-color" => @paper, "text-halo-width" => 2}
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
          "text-font" => [@font_italic],
          "text-size" => ["interpolate", ["linear"], ["zoom"], 2, 11, 6, 13],
          "text-letter-spacing" => 0.18,
          "text-max-width" => 7
        },
        "paint" => %{
          "text-color" => @pencil_text,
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
          "text-field" => ["upcase", @latin_name],
          "text-font" => [@font],
          "text-size" => ["interpolate", ["linear"], ["zoom"], 2, 10, 6, 13],
          "text-letter-spacing" => 0.3,
          "text-max-width" => 8
        },
        "paint" => %{
          "text-color" => @pencil_text,
          "text-halo-color" => @paper,
          "text-halo-width" => 2
        }
      },
      # Capitals first, then the larger cities as the chart closes in.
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
          "text-size" => 12,
          "text-letter-spacing" => 0.04,
          "text-padding" => 12
        },
        "paint" => %{
          "text-color" => @pencil_text,
          "text-halo-color" => @paper,
          "text-halo-width" => 2
        }
      }
    ]
  end
end

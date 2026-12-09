defmodule TyphoonSaturdayWeb.ChartStyleTest do
  use ExUnit.Case, async: true

  alias TyphoonSaturdayWeb.ChartStyle

  setup_all do
    %{style: ChartStyle.style()}
  end

  defp layers(style, fun), do: Enum.filter(style["layers"], fun)

  test "draws OpenFreeMap's vector tiles, whose TileJSON carries the attribution",
       %{style: style} do
    assert style["version"] == 8

    assert style["sources"]["openmaptiles"] == %{
             "type" => "vector",
             "url" => "https://tiles.openfreemap.org/planet"
           }

    assert Enum.all?(
             layers(style, &(&1["type"] != "background")),
             &(&1["source"] in ["openmaptiles", "graticule"])
           )
  end

  test "is paper and one blue ink: paper ground, inked coast", %{style: style} do
    assert [%{"paint" => %{"background-color" => "#e8edee"}}] =
             layers(style, &(&1["type"] == "background"))

    coast = Enum.find(style["layers"], &(&1["id"] == "coastline"))
    assert coast["type"] == "line"
    assert coast["source-layer"] == "water"
    assert coast["paint"]["line-color"] == "#1c3554"

    colors =
      for layer <- style["layers"],
          {key, value} <- layer["paint"] || %{},
          String.ends_with?(key, "-color"),
          is_binary(value),
          uniq: true,
          do: value

    assert Enum.sort(colors) == Enum.sort(~w(#e8edee #dde5e8 #1c3554 #71808a #56636f))
  end

  test "inks the sea's coast and outlines lakes and rivers in pencil", %{style: style} do
    coast = Enum.find(style["layers"], &(&1["id"] == "coastline"))
    shores = Enum.find(style["layers"], &(&1["id"] == "shores"))

    assert ["==", ["get", "class"], "ocean"] in coast["filter"]
    assert shores["source-layer"] == "water"
    assert ["!=", ["get", "class"], "ocean"] in shores["filter"]
    assert shores["paint"]["line-color"] == "#71808a"
  end

  test "letters every label in Routed Gothic, served by the site", %{style: style} do
    assert %{"Routed Gothic" => "/fonts/routed-gothic.woff2"} = style["font-faces"]
    refute Map.has_key?(style, "glyphs")
    refute Map.has_key?(style, "sprite")

    symbols = layers(style, &(&1["type"] == "symbol"))
    assert symbols != []

    for layer <- symbols do
      assert [font | _] = layer["layout"]["text-font"]
      assert Map.has_key?(style["font-faces"], font), layer["id"]
    end
  end

  test "names places in Latin script only, and sparsely", %{style: style} do
    for layer <- layers(style, &(&1["type"] == "symbol")) do
      assert inspect(layer["filter"]) =~ "name_en", layer["id"]
      refute inspect(layer["layout"]["text-field"]) =~ ~s("name"])
    end

    refute Enum.any?(style["layers"], &(&1["source-layer"] in ["poi", "housenumber", "building"]))
  end

  test "keeps roads off the chart at small scales", %{style: style} do
    for layer <- layers(style, &(&1["source-layer"] == "transportation")) do
      assert layer["minzoom"] >= 8, layer["id"]
      refute inspect(layer["filter"]) =~ "raceway"
    end
  end

  test "lightens roads as the chart closes in, so the circuit and rivers lead",
       %{style: style} do
    for layer <- layers(style, &(&1["source-layer"] == "transportation")) do
      assert ["interpolate", ["linear"], ["zoom"], _zoom, far | stops] =
               layer["paint"]["line-opacity"],
             layer["id"]

      near = List.last(stops)
      assert near < far and near <= 0.4, layer["id"]
    end
  end

  test "leaves an empty graticule for the browser to rule", %{style: style} do
    assert style["sources"]["graticule"] == %{
             "type" => "geojson",
             "data" => %{"type" => "FeatureCollection", "features" => []}
           }

    ids = Enum.map(style["layers"], & &1["id"])
    first_label = Enum.find_index(style["layers"], &(&1["type"] == "symbol"))
    assert Enum.find_index(ids, &(&1 == "graticule")) < first_label
  end
end

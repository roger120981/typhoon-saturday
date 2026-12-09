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

    assert Map.keys(style["sources"]) == ["openmaptiles"]

    assert Enum.all?(
             layers(style, &(&1["type"] != "background")),
             &(&1["source"] == "openmaptiles")
           )
  end

  test "is a night map: dark land, a darker sea, the coast a faint line", %{style: style} do
    assert [%{"paint" => %{"background-color" => "#161513"}}] =
             layers(style, &(&1["type"] == "background"))

    water = Enum.find(style["layers"], &(&1["id"] == "water"))
    assert water["paint"]["fill-color"] == "#090a0c"

    coast = Enum.find(style["layers"], &(&1["id"] == "coastline"))
    assert coast["type"] == "line"
    assert coast["source-layer"] == "water"
    assert coast["paint"]["line-color"] == "#5a564f"

    colors =
      for layer <- style["layers"],
          {key, value} <- layer["paint"] || %{},
          String.ends_with?(key, "-color"),
          is_binary(value),
          uniq: true,
          do: value

    assert Enum.sort(colors) ==
             Enum.sort(~w(#161513 #090a0c #5a564f #2e3b47 #34332f #46433d #8a8378 #7f93a8))
  end

  test "letters the map so it reads at 4.5:1 or better on land and sea", %{style: style} do
    for layer <- layers(style, &(&1["type"] == "symbol")) do
      assert contrast(layer["paint"]["text-color"], "#161513") >= 4.5, layer["id"]
      assert contrast(layer["paint"]["text-color"], "#090a0c") >= 4.5, layer["id"]
    end
  end

  test "outlines the sea's coast, and lakes and rivers in a cooler line", %{style: style} do
    coast = Enum.find(style["layers"], &(&1["id"] == "coastline"))
    shores = Enum.find(style["layers"], &(&1["id"] == "shores"))

    assert ["==", ["get", "class"], "ocean"] in coast["filter"]
    assert shores["source-layer"] == "water"
    assert ["!=", ["get", "class"], "ocean"] in shores["filter"]
    assert shores["paint"]["line-color"] == "#2e3b47"
  end

  test "letters every label in IBM Plex Mono, served by the site", %{style: style} do
    assert %{"IBM Plex Mono" => "/fonts/ibm-plex-mono.woff2"} = style["font-faces"]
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

  test "rules no graticule over the map", %{style: style} do
    refute Map.has_key?(style["sources"], "graticule")
    refute Enum.any?(style["layers"], &(&1["id"] == "graticule"))
  end

  # WCAG's contrast ratio of two `#rrggbb` colours.
  defp contrast(a, b) do
    [high, low] = Enum.sort([luminance(a), luminance(b)], :desc)
    (high + 0.05) / (low + 0.05)
  end

  defp luminance("#" <> hex) do
    [r, g, b] =
      for <<pair::binary-size(2) <- hex>> do
        c = String.to_integer(pair, 16) / 255
        if c <= 0.03928, do: c / 12.92, else: :math.pow((c + 0.055) / 1.055, 2.4)
      end

    0.2126 * r + 0.7152 * g + 0.0722 * b
  end
end

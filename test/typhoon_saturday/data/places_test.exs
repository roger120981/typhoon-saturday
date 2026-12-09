defmodule TyphoonSaturday.Data.PlacesTest do
  use ExUnit.Case, async: true

  alias TyphoonSaturday.Data.Places
  alias TyphoonSaturday.PluginShapes

  @places Places.geojson("data/raw")
  @by_id Map.new(@places["features"], &{&1["properties"]["id"], &1})

  defp coords(id), do: @by_id[id]["geometry"]["coordinates"]

  test "is a valid geojson-field value (plugins/geojson-field/backend/field_plugin.ex)" do
    assert PluginShapes.validate(:geojson, @places) == :ok
    assert Enum.all?(@places["features"], &(&1["geometry"]["type"] == "Point"))
  end

  test "holds the six story places" do
    assert Enum.sort(Map.keys(@by_id)) ==
             ~w(hakone_station hoyasu_levee_breach landfall_izu suzuka_circuit tategahana_gauge yokkaichi_station)
  end

  test "circuit centre and the JMA station positions" do
    assert coords("suzuka_circuit") == [136.5327, 34.8437]
    assert coords("yokkaichi_station") == [136.58, 34.94]
    assert coords("hakone_station") == [139.041667, 35.221667]
    assert @by_id["hakone_station"]["properties"]["elevation_m"] == 855.0
  end

  test "the landfall point is the JMA track at 19:00 JST, on the Izu Peninsula" do
    assert coords("landfall_izu") == [139.0, 34.9333]
    assert @by_id["landfall_izu"]["properties"]["approximate"] == true
  end

  test "approximate positions say so" do
    for id <- ~w(tategahana_gauge hoyasu_levee_breach landfall_izu) do
      props = @by_id[id]["properties"]
      assert props["approximate"] == true, id
      assert props["note"] =~ "pproximate", id
    end

    for id <- ~w(suzuka_circuit yokkaichi_station hakone_station) do
      assert @by_id[id]["properties"]["approximate"] == false, id
    end
  end
end

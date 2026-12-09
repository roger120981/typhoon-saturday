defmodule TyphoonSaturday.Data.AmedasTest do
  use ExUnit.Case, async: true

  alias TyphoonSaturday.Data.Amedas

  test "reads an AMeDAS (a1) page: rainfall only, JST interval ends turned into UTC" do
    html = File.read!("test/fixtures/data/amedas_a1_excerpt.html")
    rows = Amedas.parse_10min(html, ~D[2019-10-12])

    assert Enum.map(rows, & &1.time) == [
             ~U[2019-10-11 15:10:00Z],
             ~U[2019-10-11 15:20:00Z],
             ~U[2019-10-12 15:00:00Z]
           ]

    assert Enum.map(rows, & &1.precipitation_mm) == [0.0, 0.5, 0.0]
    assert Enum.all?(rows, &(&1.temperature_c == nil and &1.gust_ms == nil))
  end

  test "reads a station (s1) page with pressure, wind and gust columns" do
    html = File.read!("test/fixtures/data/amedas_s1_excerpt.html")
    [low, gust, midnight] = Amedas.parse_10min(html, ~D[2019-10-12])

    assert low.time == ~U[2019-10-12 09:50:00Z]
    assert {low.pressure_station_hpa, low.pressure_sea_hpa} == {976.4, 982.8}
    assert {low.wind_mean_ms, low.wind_dir, low.gust_ms, low.gust_dir} == {6.4, "N", 14.7, "NNE"}

    assert gust.time == ~U[2019-10-12 13:00:00Z]
    assert gust.gust_ms == 18.5
    assert gust.precipitation_mm == 0.0, "\"--\" means no rain"

    assert midnight.time == ~U[2019-10-12 15:00:00Z]
  end

  test "cell values: quality marks, missing and calm" do
    assert Amedas.value("12.5") == 12.5
    assert Amedas.value("12.5 )") == 12.5
    assert Amedas.value("3.0]") == nil
    assert Amedas.value("×") == nil
    assert Amedas.value("///") == nil
    assert Amedas.value("") == nil
    assert Amedas.value("--") == nil
    assert Amedas.direction("静穏") == "calm"
    assert Amedas.direction("西北西") == "WNW"
  end
end

defmodule TyphoonSaturday.Data.TimeSeriesTest do
  @moduledoc """
  The series built from the full raw inputs, checked against the totals and
  extremes published by JMA and MLIT, and against the rules of
  `plugins/time-series-field/backend/field_plugin.ex`.
  """

  use ExUnit.Case, async: true

  alias TyphoonSaturday.Data.TimeSeries
  alias TyphoonSaturday.PluginShapes

  @series TimeSeries.build("data/raw")

  # 12 October 2019 as a JST calendar day: 10-minute values ending after
  # 00:00 JST and up to 24:00 JST.
  @day_start ~U[2019-10-11 15:00:00Z]
  @day_end ~U[2019-10-12 15:00:00Z]

  defp series(name), do: Map.fetch!(@series, name)

  defp points(name, from \\ nil, to \\ nil) do
    for [t, v] <- series(name)["points"],
        time = DateTime.from_iso8601(t) |> elem(1),
        is_nil(from) or (DateTime.after?(time, from) and not DateTime.after?(time, to)),
        do: {time, v}
  end

  defp sum(points), do: points |> Enum.map(&(elem(&1, 1) || 0.0)) |> Enum.sum() |> Float.round(1)

  test "every series passes the time-series-field rules" do
    for {name, value} <- @series do
      assert PluginShapes.validate(:time_series, value) == :ok, name
      assert value["time_zone"] == "UTC"
    end
  end

  test "Hakone: 922.5 mm on 12 October and 1,001.5 mm from 10 to 13 October" do
    assert length(points("hakone_rain_10min")) == 4 * 144
    assert sum(points("hakone_rain_10min", @day_start, @day_end)) == 922.5
    assert sum(points("hakone_rain_10min")) == 1001.5

    cumulative = points("hakone_rain_cumulative")
    assert length(cumulative) == 576
    assert cumulative |> List.last() |> elem(1) == 1001.5

    assert Enum.map(cumulative, &elem(&1, 0)) ==
             Enum.map(points("hakone_rain_10min"), &elem(&1, 0))
  end

  test "Yokkaichi on 12 October: 88.5 mm, lowest pressure 982.8 hPa at 18:50, top gust 18.5 m/s at 22:00" do
    assert sum(points("yokkaichi_rain_10min", @day_start, @day_end)) == 88.5

    {time, hpa} =
      Enum.min_by(points("yokkaichi_pressure_sea_level", @day_start, @day_end), &elem(&1, 1))

    assert {time, hpa} == {~U[2019-10-12 09:50:00Z], 982.8}

    {time, gust} = Enum.max_by(points("yokkaichi_wind_gust", @day_start, @day_end), &elem(&1, 1))
    assert {time, gust} == {~U[2019-10-12 13:00:00Z], 18.5}
  end

  test "Yokkaichi series cover 11 to 13 October at 10-minute steps" do
    for name <-
          ~w(yokkaichi_rain_10min yokkaichi_pressure_sea_level yokkaichi_wind_mean yokkaichi_wind_gust) do
      assert length(points(name)) == 3 * 144, name
      assert series(name)["interval_s"] == 600
      assert series(name)["points"] |> hd() |> hd() == "2019-10-10T15:10:00Z"
      assert series(name)["points"] |> List.last() |> hd() == "2019-10-13T15:00:00Z"
    end
  end

  test "Tategahana: the sparse stated levels, peaking at 12.46 m at 03:20 JST on 13 October" do
    value = series("tategahana_water_level")
    assert value["interval_s"] == nil
    assert value["unit"] == "m"
    assert length(value["points"]) == 6

    {time, level} = Enum.max_by(points("tategahana_water_level"), &elem(&1, 1))
    assert {time, level} == {~U[2019-10-12 18:20:00Z], 12.46}
  end
end

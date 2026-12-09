defmodule TyphoonSaturday.Data.LapModelTest do
  @moduledoc """
  The illustrative 1:27.064 lap along the OSM centreline, checked against the
  rules of `plugins/lap-trace-field/backend/field_plugin.ex`, the lap time,
  the size limits, and the georeferencing back onto the centreline.
  """

  use ExUnit.Case, async: true

  alias TyphoonSaturday.Data.{Circuit, Geo, LapModel}
  alias TyphoonSaturday.PluginShapes

  @osm Circuit.load("data/raw")
  @lap Circuit.lap(@osm)
  @origin Circuit.centre(@osm)
  @model LapModel.reconstruct(@lap.points, @origin, 87.064)
  @trace @model.value
  @samples @trace["samples"]

  test "passes the lap-trace-field rules and stays far below the size caps" do
    assert PluginShapes.validate(:lap_trace, @trace) == :ok
    assert length(@samples) <= 12_000
    assert byte_size(Jason.encode!(@trace)) < 150_000
    assert PluginShapes.entry_bytes_ok?(@trace)
  end

  test "integrates to 87.064 s within 1 ms, and the last sample is at 87,064 ms" do
    assert_in_delta @model.lap_time_s, 87.064, 0.001
    assert hd(hd(@samples)) == 0
    assert hd(List.last(@samples)) == 87_064
    assert @trace["hz"] == 10
    assert length(@samples) == 872
  end

  test "covers the lap once: s runs from 0 to length_m without going back" do
    s = Enum.map(@samples, &Enum.at(&1, 1))
    assert hd(s) == 0.0
    assert List.last(s) == @trace["length_m"]
    assert s == Enum.sort(s)
    assert_in_delta @trace["length_m"], @lap.length_m, 0.01
  end

  test "x/z georeference back onto the published centreline with the inverse projection" do
    proj = Geo.projection(@origin)
    centreline = Enum.map(@lap.points, &Geo.to_local(proj, &1))

    [_t, _s, x0, z0 | _] = hd(@samples)
    {lng, lat} = Geo.to_lnglat(proj, {x0, z0})
    assert Geo.haversine_m({lng, lat}, @lap.start_finish) < 0.05

    for [_t, _s, x, z | _] <- @samples do
      point = Geo.to_local(proj, Geo.to_lnglat(proj, {x, z}))
      {nearest, _segment, _along} = Geo.closest_on_polyline(centreline, point)
      assert distance(nearest, point) < 0.05
    end
  end

  test "speeds, inputs and gears are plausible for a 2019 Formula 1 car" do
    speeds = Enum.map(@samples, &Enum.at(&1, 5))
    assert Enum.max(speeds) > 80 and Enum.max(speeds) <= 89.0
    assert Enum.min(speeds) > 15 and Enum.min(speeds) < 25

    assert Enum.all?(@samples, fn [_, _, _, _, _, _, thr, brk | _] -> thr == 0 or brk == 0 end)
    assert Enum.count(@samples, &(Enum.at(&1, 7) > 0)) > 40, "the car brakes for the corners"

    gears = @samples |> Enum.map(&List.last/1) |> Enum.uniq() |> Enum.sort()
    assert hd(gears) >= 2 and List.last(gears) == 8

    steer = Enum.map(@samples, &Enum.at(&1, 8))
    assert Enum.min(steer) < -0.2, "left-handers steer left (negative)"
    assert Enum.max(steer) > 0.2, "right-handers steer right (positive)"
  end

  test "yaw faces the direction of travel: 0 is north (-z), +pi/2 is west (-x)" do
    for [[_, _, x1, z1, yaw | _], [_, _, x2, z2 | _]] <-
          Enum.chunk_every(@samples, 2, 1, :discard),
        :math.sqrt((x2 - x1) ** 2 + (z2 - z1) ** 2) > 5 do
      travel = :math.atan2(-(x2 - x1), -(z2 - z1))
      assert abs(:math.atan2(:math.sin(travel - yaw), :math.cos(travel - yaw))) < 0.35
    end
  end

  test "yaw rounding stays inside (-pi, pi]" do
    assert LapModel.round_yaw(:math.pi()) == 3.1415
    assert LapModel.round_yaw(-:math.pi() + 1.0e-6) == 3.1415
    assert LapModel.round_yaw(-1.0) == -1.0
  end

  test "the same inputs give the same trace" do
    assert LapModel.reconstruct(@lap.points, @origin, 87.064).value == @trace
  end

  defp distance({x1, z1}, {x2, z2}), do: :math.sqrt((x2 - x1) ** 2 + (z2 - z1) ** 2)
end

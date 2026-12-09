defmodule TyphoonSaturday.Data.GeoTest do
  use ExUnit.Case, async: true

  alias TyphoonSaturday.Data.Geo

  @origin {136.5327, 34.8437}

  test "the local frame is metres: x east, z south, origin at zero" do
    proj = Geo.projection(@origin)
    assert Geo.to_local(proj, @origin) == {0.0, 0.0}

    {x, z} = Geo.to_local(proj, {136.5327, 34.8537})
    assert abs(x) < 1.0e-9
    assert_in_delta z, -1109.3, 0.5, "0.01 degree of latitude to the north is about 1109 m"

    {x, z} = Geo.to_local(proj, {136.5427, 34.8437})
    assert_in_delta x, 914.6, 0.5, "0.01 degree of longitude at 34.84 N is about 915 m"
    assert abs(z) < 1.0e-9
  end

  test "to_lnglat inverts to_local, with and without a rotation" do
    for rotation <- [0, 30, -127.5] do
      proj = Geo.projection(@origin, rotation)

      for point <- [{136.5397696, 34.8438625}, {136.52, 34.85}, {136.5429413, 34.8406874}] do
        {lng, lat} = Geo.to_lnglat(proj, Geo.to_local(proj, point))
        assert_in_delta lng, elem(point, 0), 1.0e-10
        assert_in_delta lat, elem(point, 1), 1.0e-10
      end
    end
  end

  test "a rotation turns the x axis counter-clockwise from east" do
    proj = Geo.projection(@origin, 90)
    {x, z} = Geo.to_local(proj, {136.5327, 34.8537})
    assert_in_delta x, 1109.3, 0.5
    assert abs(z) < 1.0e-6
  end

  test "haversine distance on the mean Earth radius" do
    assert_in_delta Geo.haversine_m({0, 0}, {0, 1}), 111_195.1, 0.1
    assert Geo.haversine_m(@origin, @origin) == 0.0
  end

  test "closest point of a polyline" do
    {point, segment, offset} =
      Geo.closest_on_polyline([{0.0, 0.0}, {10.0, 0.0}, {10.0, 10.0}], {4.0, 3.0})

    assert point == {4.0, 0.0}
    assert segment == 0
    assert offset == 4.0
  end
end

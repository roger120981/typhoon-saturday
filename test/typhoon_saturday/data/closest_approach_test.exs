defmodule TyphoonSaturday.Data.ClosestApproachTest do
  use ExUnit.Case, async: true

  alias TyphoonSaturday.Data.{ClosestApproach, JmaBestTrack, Jtwc}

  test "a straight track passing north of a point" do
    track = [{~U[2019-10-12 00:00:00Z], 0.0, 1.0}, {~U[2019-10-12 02:00:00Z], 2.0, 1.0}]
    result = ClosestApproach.estimate(track, {1.0, 0.0})

    assert result.time == ~U[2019-10-12 01:00:00Z]
    assert_in_delta result.distance_km, 111.2, 0.1
    assert result.position == {1.0, 1.0}
  end

  # The brief expected about 190 km around 16:20-16:30 JST. The JTWC track gives
  # 192.7 km at 16:18 JST and the JMA track 191.9 km at 16:28 JST; the minimum is
  # flat (within 1 km for about half an hour), so the minute is not significant.
  test "Hagibis passed about 190 km from the circuit in the late afternoon of 12 October" do
    point = {136.5327, 34.8437}
    jtwc = ClosestApproach.estimate(track(:jtwc), point)

    assert_in_delta jtwc.distance_km, 190, 5
    assert jtwc.time == ~U[2019-10-12 07:18:00Z]

    jma = ClosestApproach.estimate(track(:jma), point)
    assert_in_delta jma.distance_km, 190, 5
    assert jma.time == ~U[2019-10-12 07:28:00Z]

    {from, to} = ClosestApproach.window(track(:jtwc), point, 1.0)
    assert DateTime.diff(to, from, :minute) >= 20
    assert DateTime.compare(from, jtwc.time) == :lt and DateTime.compare(to, jtwc.time) == :gt
  end

  defp track(:jtwc) do
    "data/raw/jtwc/bwp202019.dat"
    |> File.read!()
    |> Jtwc.parse()
    |> Enum.map(&{&1.time, &1.lng, &1.lat})
  end

  defp track(:jma) do
    "data/raw/jma/besttrack/bst_1919_hagibis.txt"
    |> File.read!()
    |> JmaBestTrack.parse()
    |> Map.fetch!(:records)
    |> Enum.map(&{&1.time, &1.lng, &1.lat})
  end
end

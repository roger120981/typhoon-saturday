defmodule TyphoonSaturday.Data.JtwcTest do
  use ExUnit.Case, async: true

  alias TyphoonSaturday.Data.Jtwc

  @excerpt File.read!("test/fixtures/data/bdeck_excerpt.dat")

  test "groups the lines of one synoptic time into a single fix with its wind radii" do
    fixes = Jtwc.parse(@excerpt)

    assert Enum.map(fixes, &DateTime.to_iso8601(&1.time)) == [
             "2019-10-04T12:00:00Z",
             "2019-10-05T18:00:00Z",
             "2019-10-12T06:00:00Z",
             "2019-10-13T06:00:00Z"
           ]

    fix = Enum.at(fixes, 2)
    assert fix.lat == 33.7
    assert fix.lng == 138.2
    assert fix.wind_kt == 85
    assert fix.pressure_mb == 951
    assert fix.status == "TY"
    assert fix.name == "HAGIBIS"

    assert fix.radii == %{
             34 => [300, 280, 260, 360],
             50 => [176, 164, 151, 214],
             64 => [96, 89, 82, 117]
           }
  end

  test "a line without a wind-radius threshold carries no radii" do
    [first | _] = Jtwc.parse(@excerpt)
    assert first.status == "DB"
    assert first.wind_kt == 15
    assert first.radii == %{}
  end

  test "hemisphere letters set the sign of coordinates" do
    assert Jtwc.parse_coordinate("158N") == 15.8
    assert Jtwc.parse_coordinate("123S") == -12.3
    assert Jtwc.parse_coordinate("1646E") == 164.6
    assert Jtwc.parse_coordinate("1700W") == -170.0
  end

  test "lines of one time that disagree on position are rejected" do
    [a, b | _] = String.split(@excerpt, "\n")
    broken = a <> "\n" <> String.replace(a, "158N", "159N") <> "\n" <> b

    assert_raise ArgumentError, ~r/2019100412/, fn -> Jtwc.parse(broken) end
  end
end

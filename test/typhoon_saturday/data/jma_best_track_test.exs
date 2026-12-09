defmodule TyphoonSaturday.Data.JmaBestTrackTest do
  use ExUnit.Case, async: true

  alias TyphoonSaturday.Data.JmaBestTrack

  @excerpt File.read!("test/fixtures/data/jma_bst_excerpt.txt")

  test "reads the header line" do
    %{header: header} = JmaBestTrack.parse(@excerpt)
    assert header.international_number == "1919"
    assert header.name == "HAGIBIS"
    assert header.data_lines == 48
    assert header.revised == ~D[2019-11-29]
  end

  test "reads the fixed-column data lines, CRLF line ends included" do
    %{records: records} = JmaBestTrack.parse(@excerpt)
    assert length(records) == 5

    [td, ts, _, landfall, extratropical] = records

    assert td.time == ~U[2019-10-04 18:00:00Z]
    assert td.grade == 2
    assert td.lat == 15.7
    assert td.lng == 164.4
    assert td.pressure_hpa == 1008
    assert td.wind_kt == nil

    assert ts.grade == 3
    assert ts.wind_kt == 35
    assert ts.radius_30kt_nm == %{direction: "symmetric", longest: 180, shortest: 180}
    assert ts.radius_50kt_nm == nil

    assert landfall.time == ~U[2019-10-12 09:00:00Z]
    assert landfall.landfall_indicator
    assert landfall.radius_50kt_nm == %{direction: "SE", longest: 180, shortest: 140}

    assert {landfall.lat, landfall.lng, landfall.pressure_hpa, landfall.wind_kt} ==
             {34.6, 138.7, 955, 80}

    refute extratropical.landfall_indicator
    assert extratropical.grade == 6
  end
end

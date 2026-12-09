defmodule TyphoonSaturday.Data.StormTrackTest do
  use ExUnit.Case, async: true

  alias TyphoonSaturday.Data.{JmaBestTrack, Jtwc, StormTrack}
  alias TyphoonSaturday.PluginShapes

  @fixes "data/raw/jtwc/bwp202019.dat" |> File.read!() |> Jtwc.parse()
  @jma "data/raw/jma/besttrack/bst_1919_hagibis.txt" |> File.read!() |> JmaBestTrack.parse()
  @track StormTrack.from_jtwc(@fixes)

  describe "storm-track-field value from the JTWC best track" do
    test "passes the rules of storm-track-field/backend/field_plugin.ex" do
      assert PluginShapes.validate(:storm_track, @track) == :ok
      assert PluginShapes.entry_bytes_ok?(@track)
    end

    test "holds every b-deck fix once, in time order, in the stored (normalized) form" do
      assert @track["storm_id"] == "WP202019"
      assert @track["name"] == "Hagibis"
      assert length(@track["fixes"]) == 39

      times = Enum.map(@track["fixes"], & &1["time"])
      assert hd(times) == "2019-10-04T12:00:00Z"
      assert List.last(times) == "2019-10-13T12:00:00Z"
      assert times == Enum.sort(times)

      for fix <- @track["fixes"] do
        assert fix |> Map.keys() |> Enum.sort() ==
                 ~w(lat lng pressure_mb radii_34_nm radii_50_nm radii_64_nm record status time wind_kt)

        assert fix["record"] == ""
      end
    end

    test "maps JTWC typhoon and super typhoon to HU and keeps the agency code aside" do
      statuses = @track["fixes"] |> Enum.map(& &1["status"]) |> Enum.uniq()
      assert statuses == ~w(DB TD TS HU EX)

      mapped = StormTrack.agency_classification(@fixes)
      assert Enum.all?(mapped, &(&1["status"] == "HU" and &1["jtwc_status"] in ~w(TY ST)))
      assert Enum.count(mapped, &(&1["jtwc_status"] == "ST")) == 13
      assert length(mapped) == Enum.count(@track["fixes"], &(&1["status"] == "HU"))
    end

    test "keeps 1-minute peak intensity and the radii of the Japan approach" do
      peak = Enum.max_by(@track["fixes"], & &1["wind_kt"])

      assert {peak["time"], peak["wind_kt"], peak["pressure_mb"]} ==
               {"2019-10-07T10:00:00Z", 160, 898}

      assert Enum.min_by(@track["fixes"], & &1["pressure_mb"])["pressure_mb"] == 890

      fix = Enum.find(@track["fixes"], &(&1["time"] == "2019-10-12T06:00:00Z"))
      assert fix["radii_34_nm"] == [300, 280, 260, 360]
      assert fix["radii_50_nm"] == [176, 164, 151, 214]
      assert fix["radii_64_nm"] == [96, 89, 82, 117]

      first = hd(@track["fixes"])
      assert {first["radii_34_nm"], first["radii_50_nm"], first["radii_64_nm"]} == {nil, nil, nil}
    end

    test "agrees with the JTWC columns of IBTrACS at every b-deck time" do
      ibtracs =
        "data/raw/ibtracs/hagibis_ibtracs.csv"
        |> File.stream!()
        |> Stream.drop(1)
        |> Enum.map(&String.split(String.trim_trailing(&1), ","))
        |> Map.new(fn row -> {Enum.at(row, 6), row} end)

      for fix <- @track["fixes"] do
        key = fix["time"] |> String.replace("T", " ") |> String.trim_trailing("Z")
        row = Map.fetch!(ibtracs, key)

        assert String.to_float(Enum.at(row, 19)) == fix["lat"], key
        assert String.to_float(Enum.at(row, 20)) == fix["lng"], key
        assert String.to_integer(Enum.at(row, 23)) == fix["wind_kt"], key
        assert String.to_integer(Enum.at(row, 24)) == fix["pressure_mb"], key
      end
    end
  end

  describe "JMA labels (10-minute winds, kept apart from the JTWC series)" do
    @labels StormTrack.jma_labels(@jma)

    test "reads all 48 JMA records" do
      assert length(@jma.records) == @jma.header.data_lines
    end

    test "names the agency and the averaging period" do
      assert @labels["agency"] =~ "Japan Meteorological Agency"
      assert @labels["wind_averaging"] =~ "10-minute"
      assert @labels["storm"]["international_number"] == "1919"
    end

    test "marks the milestones of the JMA best track" do
      by_id = Map.new(@labels["milestones"], &{&1["id"], &1})

      assert by_id["tropical_storm"]["time"] == "2019-10-05T18:00:00Z"
      assert by_id["typhoon"]["time"] == "2019-10-06T12:00:00Z"

      assert {by_id["peak"]["time"], by_id["peak"]["until"]} ==
               {"2019-10-07T12:00:00Z", "2019-10-10T06:00:00Z"}

      assert {by_id["peak"]["pressure_hpa"], by_id["peak"]["wind_kt"]} == {915, 105}

      landfall = by_id["landfall"]
      assert landfall["time"] == "2019-10-12T09:00:00Z"
      assert {landfall["lat"], landfall["lng"]} == {34.6, 138.7}
      assert {landfall["pressure_hpa"], landfall["wind_kt"]} == {955, 80}
      assert landfall["statement"] =~ "Izu Peninsula"

      assert by_id["weakened"]["time"] == "2019-10-12T18:00:00Z"
      assert by_id["extratropical"]["time"] == "2019-10-13T03:00:00Z"
    end
  end
end

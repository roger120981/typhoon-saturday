defmodule TyphoonSaturday.Data.StormTrack do
  @moduledoc """
  Builds the Hagibis storm-track field value from the JTWC best track, and a
  separate set of JMA labels.

  The two agencies are never mixed in one series: JTWC reports 1-minute
  winds, JMA 10-minute winds. The storm-track field only knows the HURDAT2
  statuses (`DB TD TS HU EX SD SS LO WV DS`), so JTWC's typhoon (`TY`) and
  super typhoon (`ST`) are stored as `HU`; `agency_classification/1` keeps the
  original codes for the manifest.
  """

  alias TyphoonSaturday.Data.Jtwc

  @status_map %{"TY" => "HU", "ST" => "HU"}
  @plugin_statuses ~w(DB TD TS HU EX SD SS LO WV DS)

  @source "JTWC best track (b-deck bwp202019.dat), 1-minute sustained winds. " <>
            "JTWC status TY and ST (super typhoon) stored as HU."

  @grades %{
    2 => "TD",
    3 => "TS",
    4 => "STS",
    5 => "TY",
    6 => "L",
    7 => "entering",
    9 => "TS+"
  }

  @doc "The storm-track field value, in its stored (normalized) form."
  @spec from_jtwc([Jtwc.fix()]) :: map()
  def from_jtwc([first | _] = fixes) do
    %{
      "storm_id" => first.storm_id,
      "name" => fixes |> List.last() |> Map.fetch!(:name) |> String.capitalize(),
      "source" => @source,
      "fixes" => Enum.map(fixes, &fix/1)
    }
  end

  @doc "The fixes whose JTWC status had to be mapped, with both codes."
  @spec agency_classification([Jtwc.fix()]) :: [map()]
  def agency_classification(fixes) do
    for fix <- fixes, Map.has_key?(@status_map, fix.status) do
      %{"time" => iso(fix.time), "jtwc_status" => fix.status, "status" => status(fix.status)}
    end
  end

  @doc """
  Milestones of the JMA best track for text labels: tropical storm, typhoon,
  peak, landfall, weakening below typhoon and extratropical transition.
  """
  @spec jma_labels(%{header: map(), records: [map()]}) :: map()
  def jma_labels(%{header: header, records: records}) do
    typhoon_end = records |> Enum.filter(&(&1.grade == 5)) |> List.last()
    min_pressure = records |> Enum.map(& &1.pressure_hpa) |> Enum.min()
    peak = Enum.filter(records, &(&1.pressure_hpa == min_pressure))

    milestones = [
      milestone(
        "tropical_storm",
        Enum.find(records, &(&1.grade == 3)),
        "Named Tropical Storm Hagibis"
      ),
      milestone("typhoon", Enum.find(records, &(&1.grade == 5)), "Becomes a typhoon"),
      "peak"
      |> milestone(hd(peak), "Peak intensity")
      |> Map.put("until", iso(List.last(peak).time)),
      "landfall"
      |> milestone(Enum.find(records, & &1.landfall_indicator), "Landfall on the Izu Peninsula")
      |> Map.put(
        "statement",
        "JMA: landfall on the Izu Peninsula shortly before 19:00 JST on 12 October 2019 " <>
          "(large and strong). The best-track line carries the landfall indicator: landfall " <>
          "happened within one hour after this time."
      ),
      milestone(
        "weakened",
        Enum.find(records, &(DateTime.after?(&1.time, typhoon_end.time) and &1.grade < 5)),
        "Weakens below typhoon strength"
      ),
      milestone("extratropical", Enum.find(records, &(&1.grade == 6)), "Becomes extratropical")
    ]

    %{
      "agency" => "Japan Meteorological Agency (RSMC Tokyo) best track",
      "wind_averaging" => "10-minute sustained wind, knots",
      "note" =>
        "Labels only. JMA 10-minute winds are not comparable with the JTWC 1-minute winds " <>
          "of the storm track and must not be plotted in the same series.",
      "storm" => %{
        "international_number" => header.international_number,
        "name" => header.name,
        "revised" => Date.to_iso8601(header.revised)
      },
      "milestones" => milestones
    }
  end

  defp milestone(id, record, label) do
    %{
      "id" => id,
      "label" => label,
      "time" => iso(record.time),
      "lat" => record.lat,
      "lng" => record.lng,
      "grade" => Map.fetch!(@grades, record.grade),
      "pressure_hpa" => record.pressure_hpa,
      "wind_kt" => record.wind_kt
    }
  end

  defp fix(fix) do
    %{
      "time" => iso(fix.time),
      "lng" => fix.lng,
      "lat" => fix.lat,
      "status" => status(fix.status),
      "wind_kt" => fix.wind_kt,
      "pressure_mb" => fix.pressure_mb,
      "record" => "",
      "radii_34_nm" => radii(fix.radii[34]),
      "radii_50_nm" => radii(fix.radii[50]),
      "radii_64_nm" => radii(fix.radii[64])
    }
  end

  defp status(code) do
    mapped = Map.get(@status_map, code, code)

    if mapped in @plugin_statuses,
      do: mapped,
      else: raise(ArgumentError, "no storm-track status for JTWC code #{inspect(code)}")
  end

  defp radii([0, 0, 0, 0]), do: nil
  defp radii(quadrants), do: quadrants

  defp iso(%DateTime{} = time), do: DateTime.to_iso8601(time)
end

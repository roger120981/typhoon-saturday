defmodule TyphoonSaturday.Data.TimeSeries do
  @moduledoc """
  Time-series field values: JMA 10-minute observations at Hakone and
  Yokkaichi, and the Chikuma River levels at Tategahana stated in MLIT's flash
  report.

  One value holds one variable. Times are UTC; a 10-minute value is stamped at
  the end of its interval, as JMA does. Every value is in the stored
  (normalized) form of the time-series field.
  """

  alias TyphoonSaturday.Data.Amedas

  @jma_url "https://www.data.jma.go.jp/stats/etrn/view/"
  @hakone_url @jma_url <>
                "10min_a1.php?prec_no=46&block_no=0390&year=2019&month=10&day=12&view=p1"
  @yokkaichi_url @jma_url <>
                   "10min_s1.php?prec_no=53&block_no=47684&year=2019&month=10&day=12&view=p1"
  @interval_note "10-minute values stamped at the end of each interval, JST converted to UTC."

  @doc "Every series, keyed by name (the output file name without `.json`)."
  @spec build(Path.t()) :: %{String.t() => map()}
  def build(raw), do: Map.new(items(raw), &{Path.rootname(&1.file), &1.value})

  @doc "Every series as a build item (see `TyphoonSaturday.Data.Build`)."
  @spec items(Path.t()) :: [map()]
  def items(raw) do
    hakone = read_days(raw, "hakone_0390", Date.range(~D[2019-10-10], ~D[2019-10-13]))
    yokkaichi = read_days(raw, "yokkaichi_47684", Date.range(~D[2019-10-11], ~D[2019-10-13]))
    {levels, thresholds} = read_tategahana(raw)

    hakone_source =
      "Japan Meteorological Agency, past weather data, AMeDAS Hakone (Kanagawa, 0390). " <>
        @interval_note <> " Edited."

    yokkaichi_source =
      "Japan Meteorological Agency, past weather data, Yokkaichi weather station (Mie, 47684). " <>
        @interval_note <> " Edited."

    [
      jma_item("hakone_rain_10min", "jma_amedas",
        variable: "precipitation_10min",
        label: "Hakone 10-minute rainfall, 10-13 Oct 2019 (JST days)",
        unit: "mm",
        source: hakone_source,
        source_url: @hakone_url,
        points: points(hakone, :precipitation_mm)
      ),
      jma_item("hakone_rain_cumulative", "jma_amedas",
        kind: "derived",
        variable: "precipitation_cumulative",
        label: "Hakone cumulative rainfall from 00:00 JST 10 Oct 2019",
        unit: "mm",
        source: hakone_source <> " Running sum of the 10-minute values.",
        source_url: @hakone_url,
        points: cumulative(points(hakone, :precipitation_mm))
      ),
      jma_item("yokkaichi_rain_10min", "jma_station",
        variable: "precipitation_10min",
        label: "Yokkaichi 10-minute rainfall, 11-13 Oct 2019 (JST days)",
        unit: "mm",
        source: yokkaichi_source,
        source_url: @yokkaichi_url,
        points: points(yokkaichi, :precipitation_mm)
      ),
      jma_item("yokkaichi_pressure_sea_level", "jma_station",
        variable: "sea_level_pressure",
        label: "Yokkaichi sea-level pressure, 11-13 Oct 2019",
        unit: "hPa",
        source: yokkaichi_source,
        source_url: @yokkaichi_url,
        points: points(yokkaichi, :pressure_sea_hpa)
      ),
      jma_item("yokkaichi_wind_mean", "jma_station",
        variable: "wind_speed_10min_mean",
        label: "Yokkaichi 10-minute mean wind speed, 11-13 Oct 2019",
        unit: "m/s",
        source: yokkaichi_source,
        source_url: @yokkaichi_url,
        points: points(yokkaichi, :wind_mean_ms)
      ),
      jma_item("yokkaichi_wind_gust", "jma_station",
        variable: "wind_gust_10min_max",
        label: "Yokkaichi peak gust in each 10 minutes, 11-13 Oct 2019",
        unit: "m/s",
        source: yokkaichi_source,
        source_url: @yokkaichi_url,
        points: points(yokkaichi, :gust_ms)
      ),
      %{
        file: "tategahana_water_level.json",
        field_type: "time-series-field",
        kind: "edited",
        title: "Chikuma River water level at Tategahana (stated values, sparse)",
        sources: ["mlit_chikuma"],
        notes: [
          "Sparse: only the #{length(levels)} levels stated in the MLIT flash report " <>
            "(peak and record values, and the readings given with gauge photos). " <>
            "The report's hydrograph is an image and was not digitized.",
          "Levels are metres above the gauge zero, not an elevation."
        ],
        extra: %{"thresholds_m" => thresholds},
        value:
          series(
            variable: "water_level",
            label: "Chikuma River water level at Tategahana, 12-13 Oct 2019 (stated values)",
            unit: "m",
            datum: "Tategahana gauge zero",
            interval_s: nil,
            source:
              "MLIT Hokuriku Regional Development Bureau, Chikuma River Office: flash report on " <>
                "the Chikuma and Sai rivers flood (updated 17 Jun 2020), stated values, JST " <>
                "converted to UTC. Edited.",
            source_url: "https://www.hrr.mlit.go.jp/chikuma/",
            points: levels
          )
      }
    ]
  end

  defp jma_item(name, source_id, opts) do
    {kind, opts} = Keyword.pop(opts, :kind, "edited")

    %{
      file: name <> ".json",
      field_type: "time-series-field",
      kind: kind,
      title: Keyword.fetch!(opts, :label),
      sources: [source_id],
      notes: [@interval_note],
      extra: %{},
      value: series([{:interval_s, 600} | opts])
    }
  end

  defp series(opts) do
    %{
      "variable" => Keyword.fetch!(opts, :variable),
      "label" => Keyword.fetch!(opts, :label),
      "unit" => Keyword.fetch!(opts, :unit),
      "datum" => Keyword.get(opts, :datum),
      "interval_s" => Keyword.fetch!(opts, :interval_s),
      "time_zone" => "UTC",
      "source" => Keyword.fetch!(opts, :source),
      "source_url" => Keyword.fetch!(opts, :source_url),
      "points" => Keyword.fetch!(opts, :points)
    }
  end

  defp read_days(raw, prefix, days) do
    Enum.flat_map(days, fn day ->
      file = "#{prefix}_#{Calendar.strftime(day, "%Y%m%d")}.html"
      raw |> Path.join(Path.join("jma/amedas", file)) |> File.read!() |> Amedas.parse_10min(day)
    end)
  end

  defp points(rows, element), do: Enum.map(rows, &[iso(&1.time), Map.fetch!(&1, element)])

  defp cumulative(points) do
    {points, _total} =
      Enum.map_reduce(points, 0.0, fn [time, value], total ->
        total = Float.round(total + (value || 0.0), 1)
        {[time, total], total}
      end)

    points
  end

  defp read_tategahana(raw) do
    rows =
      raw
      |> Path.join("mlit/tategahana.csv")
      |> File.read!()
      |> String.split(["\r\n", "\n"], trim: true)
      |> tl()
      |> Enum.map(&String.split(&1, ",", parts: 5))

    levels =
      for ["reading", jst, value, _page, _label] <- rows do
        [jst |> jst_to_utc() |> iso(), String.to_float(value)]
      end

    thresholds =
      for ["threshold", "", value, page, label] <- rows do
        %{
          "label" => label,
          "value_m" => String.to_float(value),
          "pdf_page" => String.to_integer(page)
        }
      end

    {levels, thresholds}
  end

  defp jst_to_utc(text) do
    (text <> ":00")
    |> NaiveDateTime.from_iso8601!()
    |> NaiveDateTime.add(-9, :hour)
    |> DateTime.from_naive!("Etc/UTC")
  end

  defp iso(%DateTime{} = time), do: DateTime.to_iso8601(time)
end

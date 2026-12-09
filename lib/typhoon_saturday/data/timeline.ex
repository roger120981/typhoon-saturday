defmodule TyphoonSaturday.Data.Timeline do
  @moduledoc """
  The story timeline: the circuit, the storms that shaped the region and the
  Japanese Grand Prix weekends that met bad weather.

  Each event's `date` is a stored fuzzy-date field value (`year`, `month`,
  `day`, `precision`, `circa`). `date_check` says to what precision the
  event's listed sources confirm that date: `day`, `month`, or `none` (the date
  comes from the story research and no source here confirms it). Sources
  confirm dates; the short descriptions summarise the story research and the
  cited pages.

  The two historic typhoons take their dates and tolls from the JMA disaster
  pages in `data/raw/jma/history`.
  """

  alias TyphoonSaturday.Data.Sources

  @doc "The timeline document built from the raw inputs."
  @spec build(Path.t()) :: map()
  def build(raw) do
    kanogawa = jma_history(Path.join(raw, "jma/history/19580926.html"))
    isewan = jma_history(Path.join(raw, "jma/history/19590926.html"))

    events = [
      event("kanogawa_typhoon", day(kanogawa.date), "day", ["jma_hist_kanogawa"],
        title: "The Kanogawa Typhoon floods the Izu Peninsula",
        description:
          "Typhoon No. 22 of 1958 skirts the southern tip of the Izu Peninsula on the night of " <>
            "26 September. The Kano River floods: #{kanogawa.dead} dead and #{kanogawa.missing} " <>
            "missing (JMA)."
      ),
      event("isewan_typhoon", day(isewan.date), "day", ["jma_hist_isewan"],
        title: "The Isewan Typhoon strikes Ise Bay",
        description:
          "Typhoon No. 15 of 1959 makes landfall west of Cape Shionomisaki around 18:00 on 26 " <>
            "September. A storm surge floods the Ise Bay coast: #{isewan.dead} dead and " <>
            "#{isewan.missing} missing (JMA)."
      ),
      event("circuit_proposed", month(1959, 12), "none", [],
        title: "A racing circuit is proposed",
        description:
          "Honda's plan for a permanent racing circuit in Japan, the future Suzuka Circuit, is " <>
            "proposed."
      ),
      event("circuit_designed", year(1962), "none", [],
        title: "The figure-of-eight layout is designed",
        description:
          "Dutch circuit designer John Hugenholtz draws the figure-of-eight layout, in which " <>
            "the track crosses over itself on a bridge."
      ),
      event("circuit_completed", day(~D[1962-09-20]), "month", ["operator_history"],
        title: "Suzuka Circuit is completed",
        description:
          "The circuit in Suzuka, Mie Prefecture, near the Ise Bay coast, is completed. The " <>
            "original course is 6,004 m long."
      ),
      event("first_f1_race", day(~D[1987-11-01]), "day", ["f1_results", "operator_history"],
        title: "Formula 1 races at Suzuka for the first time",
        description: "Suzuka hosts the Japanese Grand Prix for the first time."
      ),
      event("race_2004_ma_on", day(~D[2004-10-10]), "day", ["f1_results"],
        title: "Typhoon Ma-on takes Saturday",
        description:
          "Typhoon Ma-on forces the cancellation of Saturday's sessions. Qualifying runs on " <>
            "Sunday morning, and the race follows the same day."
      ),
      event("qualifying_2010_rain", day(~D[2010-10-10]), "day", ["f1_results"],
        title: "Rain postpones qualifying",
        description:
          "Heavy rain postpones Saturday's qualifying to Sunday morning, hours before the race."
      ),
      event("race_2014_heavy_rain", day(~D[2014-10-05]), "day", ["f1_results"],
        title: "A race in heavy rain",
        description:
          "The race is run in heavy rain and stopped after Jules Bianchi's accident. The FIA " <>
            "Accident Panel reported in December 2014."
      ),
      event("saturday_cancelled_2019", day(~D[2019-10-12]), "day", ["f1_results", "jma_report"],
        title: "Typhoon Hagibis takes Saturday",
        description:
          "With Typhoon Hagibis approaching, all of Saturday's track activity is cancelled, " <>
            "including final practice and qualifying. The storm makes landfall on the Izu " <>
            "Peninsula that evening."
      ),
      event("qualifying_and_race_2019", day(~D[2019-10-13]), "day", ["f1_results"],
        title: "Qualifying and the race on one Sunday",
        description:
          "Qualifying runs on Sunday morning and the race in the afternoon. Sebastian Vettel " <>
            "takes pole in 1:27.064."
      ),
      event("race_2024_spring", day(~D[2024-04-07]), "day", ["f1_results"],
        title: "The race moves to spring",
        description:
          "The Japanese Grand Prix is held in spring, on 7 April, instead of in the autumn."
      )
    ]

    ids = events |> Enum.flat_map(& &1["sources"]) |> Enum.uniq()

    %{
      "about" =>
        "Story timeline. Each date is a fuzzy-date field value; date_check gives the " <>
          "precision to which the listed sources confirm it (none: from the story research).",
      "sources" => Sources.take(ids),
      "events" => Enum.sort_by(events, &sort_key(&1["date"]))
    }
  end

  @doc "The first day of the event on a JMA weather-disaster page."
  @spec jma_history_date(Path.t()) :: Date.t()
  def jma_history_date(path), do: jma_history(path).date

  defp jma_history(path) do
    text = path |> File.read!() |> halfwidth()

    [year, month, day] =
      Regex.run(~r/（(\d{4})年）\s*(\d{1,2})月(\d{1,2})日/u, text, capture: :all_but_first)

    [dead, missing] = Regex.run(~r/死者([\d,]+)名、行方不明者([\d,]+)名/u, text, capture: :all_but_first)

    %{
      date: Date.new!(String.to_integer(year), String.to_integer(month), String.to_integer(day)),
      dead: dead,
      missing: missing
    }
  end

  # Full-width digits (U+FF10..U+FF19) to ASCII.
  defp halfwidth(text) do
    for <<c::utf8 <- text>>, into: "" do
      if c in 0xFF10..0xFF19, do: <<c - 0xFF10 + ?0>>, else: <<c::utf8>>
    end
  end

  defp event(id, date, date_check, sources, opts) do
    %{
      "id" => id,
      "date" => date,
      "date_check" => date_check,
      "title" => Keyword.fetch!(opts, :title),
      "description" => Keyword.fetch!(opts, :description),
      "sources" => sources
    }
  end

  defp day(%Date{} = d), do: date(d.year, d.month, d.day, "day")
  defp month(year, month), do: date(year, month, nil, "month")
  defp year(year), do: date(year, nil, nil, "year")

  defp date(year, month, day, precision) do
    %{"year" => year, "month" => month, "day" => day, "precision" => precision, "circa" => false}
  end

  defp sort_key(%{"year" => y, "month" => m, "day" => d}), do: {y, m || 0, d || 0}
end

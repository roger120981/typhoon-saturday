defmodule TyphoonSaturday.Data.Amedas do
  @moduledoc """
  Reader for JMA's "past weather data" 10-minute pages (過去の気象データ検索,
  `10min_a1.php` for AMeDAS stations and `10min_s1.php` for weather stations),
  saved as HTML.

  The data table (`id="tablefix1"`) has one row per 10 minutes. The time in the
  first cell is the end of the interval in JST, from `00:10` to `24:00` (the
  following midnight). Rows are returned with that end time in UTC.

  Cell values follow JMA's notation: a number, `--` when there was no
  phenomenon (no rain), `///` or empty when the element is not observed, `×`
  when missing, `#` when doubtful, a trailing `)` for a quasi-normal value
  (kept) and a trailing `]` for a value with insufficient data (dropped).

  Only the table markup is read, with regular expressions; there is no HTML
  parser dependency.
  """

  @directions %{
    "北" => "N",
    "北北東" => "NNE",
    "北東" => "NE",
    "東北東" => "ENE",
    "東" => "E",
    "東南東" => "ESE",
    "南東" => "SE",
    "南南東" => "SSE",
    "南" => "S",
    "南南西" => "SSW",
    "南西" => "SW",
    "西南西" => "WSW",
    "西" => "W",
    "西北西" => "WNW",
    "北西" => "NW",
    "北北西" => "NNW",
    "静穏" => "calm"
  }

  # Cell order after the time cell, per page layout.
  @columns %{
    amedas: ~w(precipitation_mm temperature_c humidity_pct wind_mean_ms wind_dir gust_ms gust_dir
               sunshine_min)a,
    station: ~w(pressure_station_hpa pressure_sea_hpa precipitation_mm temperature_c humidity_pct
                wind_mean_ms wind_dir gust_ms gust_dir sunshine_min)a
  }

  @elements ~w(pressure_station_hpa pressure_sea_hpa precipitation_mm temperature_c humidity_pct
               wind_mean_ms wind_dir gust_ms gust_dir sunshine_min)a

  @doc """
  Parses one day's page. `date` is the JST calendar day the page shows. Every
  row has all elements as keys; those a station does not observe are `nil`.
  """
  @spec parse_10min(String.t(), Date.t()) :: [map()]
  def parse_10min(html, %Date{} = date) do
    rows = Regex.scan(~r/<tr class="mtx"[^>]*>(.*?)<\/tr>/s, html, capture: :all_but_first)
    layout = if html =~ "気圧(hPa)", do: :station, else: :amedas
    blank = Map.new(@elements, &{&1, nil})

    for [row] <- rows,
        [time | values] = cells(row),
        Regex.match?(~r/\A\d\d:\d\d\z/, time) do
      @columns
      |> Map.fetch!(layout)
      |> Enum.zip(values)
      |> Map.new(fn {element, text} -> {element, parse(element, text)} end)
      |> then(&Map.merge(blank, &1))
      |> Map.put(:time, utc(date, time))
    end
  end

  @doc "A numeric cell, or `nil` when it holds no usable value."
  @spec value(String.t()) :: float() | nil
  def value(text) do
    case text |> String.trim() |> String.trim_trailing(")") |> String.trim() |> Float.parse() do
      {number, ""} -> number
      _ -> nil
    end
  end

  @doc "A 16-point wind direction in English abbreviations, `calm`, or `nil`."
  @spec direction(String.t()) :: String.t() | nil
  def direction(text), do: Map.get(@directions, String.trim(text))

  defp parse(:precipitation_mm, text) do
    if String.trim(text) == "--", do: 0.0, else: value(text)
  end

  defp parse(element, text) when element in [:wind_dir, :gust_dir], do: direction(text)
  defp parse(_element, text), do: value(text)

  defp cells(row) do
    ~r/<t[dh][^>]*>(.*?)<\/t[dh]>/s
    |> Regex.scan(row, capture: :all_but_first)
    |> Enum.map(fn [cell] ->
      cell |> String.replace(~r/<[^>]+>/, "") |> unescape() |> String.trim()
    end)
  end

  defp unescape(text) do
    text
    |> String.replace("&nbsp;", " ")
    |> String.replace("&lt;", "<")
    |> String.replace("&gt;", ">")
    |> String.replace("&amp;", "&")
  end

  defp utc(date, "24:00"), do: utc(Date.add(date, 1), "00:00")

  defp utc(date, <<hh::binary-2, ":", mm::binary-2>>) do
    date
    |> NaiveDateTime.new!(Time.new!(String.to_integer(hh), String.to_integer(mm), 0))
    |> NaiveDateTime.add(-9, :hour)
    |> DateTime.from_naive!("Etc/UTC")
  end
end

defmodule TyphoonSaturdayWeb.Records do
  @moduledoc """
  The instrument records the chapters print on the chart, prepared on the
  server: where each goes in its chapter, its title stating the finding,
  its source line and the text that stands for its drawing.

  Every value comes from the story's datasets (`TyphoonSaturday.Content`):
  the 10-minute observations at Yokkaichi and Hakone, the stated levels of
  the Chikuma at Tategahana, the reconstructed lap and the timeline. Titles
  and summaries are split into text and measured figures
  (`TyphoonSaturday.Units.Copy`), so they read in the reader's units. The
  browser draws the records themselves (`assets/js/figures`).

  Chapters 3 to 5 pin their records in a stage after their second
  paragraph: the record stays in view while the reader scrolls through the
  stage, and the chart's time runs over it. Chapter 6 closes on the
  timeline. A record whose dataset is missing is left out.
  """

  alias TyphoonSaturday.Units.Copy

  # Saturday 12 October, and the night after it, as UTC times.
  @saturday {"2019-10-11T15:00:00Z", "2019-10-12T15:00:00Z"}
  @night {"2019-10-12T06:00:00Z", "2019-10-12T20:00:00Z"}

  @placements %{
    "saturday-the-empty-circuit" => {:stage, 2},
    "where-the-storm-landed" => {:stage, 2},
    "sunday-10-am" => {:stage, 2},
    "it-had-happened-before" => {:timeline, 3}
  }

  @lap_notice "Illustrative reconstruction, not official telemetry"

  @scale [
    {3, "a session moved to another day, or the race stopped"},
    {4, "a full day of track activity cancelled"},
    {5, "the race cancelled"}
  ]

  @months ~w(Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec)
  @days ~w(Mon Tue Wed Thu Fri Sat Sun)
  @numbers ~w(zero one two three four five six seven eight nine ten eleven twelve)

  @doc """
  The chapter's paragraphs after its lead, as blocks: a note per paragraph
  (`mark` is `"p2"`, `"p3"`, ... for the runtime) and the chapter's records
  after the paragraph they belong to. `fetch` returns a dataset's decoded
  value by key, or nil.
  """
  @spec blocks(String.t(), [list()], (String.t() -> map() | nil)) :: [map()]
  def blocks(chapter_id, rest, fetch) do
    notes = rest |> Enum.with_index(2) |> Enum.map(fn {s, n} -> note(s, n) end)

    case {Map.get(@placements, chapter_id), records(chapter_id, fetch)} do
      {_placement, nil} -> notes
      {{_kind, after_paragraph}, block} -> insert_after(notes, after_paragraph, block)
      {nil, _block} -> notes
    end
  end

  @doc """
  The legend's note on the wind rings: what JTWC's rings are, against the
  strongest winds measured near the circuit on Saturday, at Yokkaichi. Nil
  when either of Yokkaichi's wind series is missing.
  """
  @spec rings_note((String.t() -> map() | nil)) :: list() | nil
  def rings_note(fetch) do
    with %{} = mean <- series(fetch, "yokkaichi_wind_mean"),
         %{} = gust <- series(fetch, "yokkaichi_wind_gust") do
      {_at, highest} = mean_or_gust(mean)
      {_at, strongest} = mean_or_gust(gust)

      Copy.segments(
        "Wind rings are JTWC's estimate of the farthest reach of 34-, 50- and 64-knot one-minute winds " <>
          "in each quarter of the storm, not winds measured at any place. At Yokkaichi, near the circuit, " <>
          "the strongest 10-minute mean wind on Saturday was #{one(highest)} m/s and the strongest gust #{one(strongest)} m/s."
      )
    end
  end

  defp note(segments, n), do: %{kind: :note, mark: "p#{n}", segments: segments}

  defp insert_after(notes, paragraph, block) do
    {before, rest} = Enum.split_with(notes, &(paragraph_number(&1) <= paragraph))
    before ++ [block] ++ rest
  end

  defp paragraph_number(%{mark: "p" <> n}), do: String.to_integer(n)

  defp records("saturday-the-empty-circuit", fetch) do
    with %{} = rain <- series(fetch, "yokkaichi_rain_10min"),
         %{} = hakone <- series(fetch, "hakone_rain_10min"),
         %{} = pressure <- series(fetch, "yokkaichi_pressure_sea_level"),
         %{} = mean <- series(fetch, "yokkaichi_wind_mean"),
         %{} = gust <- series(fetch, "yokkaichi_wind_gust") do
      stage("saturday-the-empty-circuit", @saturday, [
        rain_record(rain, hakone),
        pressure_record(pressure),
        wind_record(mean, gust)
      ])
    end
  end

  defp records("where-the-storm-landed", fetch) do
    with %{} = river <- series(fetch, "tategahana_water_level") do
      stage("where-the-storm-landed", @night, [river_record(river)])
    end
  end

  defp records("sunday-10-am", fetch) do
    with %{"trace" => %{"samples" => [_ | _]}} = lap <- fetch.("suzuka_lap_trace") do
      "sunday-10-am" |> stage({nil, nil}, [lap_record(lap)]) |> Map.put(:play, true)
    end
  end

  defp records("it-had-happened-before", fetch) do
    with %{"events" => [_ | _] = events} <- fetch.("timeline"), do: timeline(events)
  end

  defp records(_chapter_id, _fetch), do: nil

  defp stage(chapter_id, {from, to}, records) do
    %{
      kind: :stage,
      id: chapter_id <> "-records",
      from: from,
      to: to,
      records: records,
      play: false
    }
  end

  # -- Saturday at Yokkaichi, and at Hakone ------------------------------------

  defp rain_record(yokkaichi, hakone) do
    near = total(yokkaichi, @saturday)
    far = total(hakone, @saturday)

    %{
      id: "rain",
      title:
        Copy.segments(
          "On Saturday, Hakone had #{times(far / near)} the rain that fell near the circuit"
        ),
      summary:
        Copy.segments(
          "Rain added up through Saturday 12 October from 00:00 JST, on one scale: " <>
            "#{one(near)} mm at Yokkaichi, the nearest weather station to the circuit, and " <>
            "#{one(far)} mm at Hakone, more than any weather station in Japan had recorded in one calendar day."
        ),
      source: "#{joint_credit(hakone, yokkaichi)} 10-minute totals added up from 00:00 JST.",
      table: nil,
      notice: nil
    }
  end

  # Two JMA stations under one credit: "Source: Japan Meteorological Agency
  # website (AMeDAS Hakone and Yokkaichi), edited."
  defp joint_credit(%{credit: a}, %{credit: b}) do
    pattern = ~r/^(Source: .+?) \((.+)\), (edited)$/

    case {Regex.run(pattern, a), Regex.run(pattern, b)} do
      {[_, source, first, edited], [_, source, second, edited]} ->
        "#{source} (#{first} and #{second}), #{edited}."

      _other ->
        "#{a}; #{b}."
    end
  end

  defp pressure_record(pressure) do
    points = within(pressure.points, @saturday)
    {low_at, low} = Enum.min_by(points, &elem(&1, 1))
    {_, first} = hd(points)
    {_, last} = List.last(points)

    %{
      id: "pressure",
      title:
        Copy.segments(
          "At Yokkaichi the pressure fell to #{one(low)} hPa, its lowest, at #{clock(low_at)}"
        ),
      summary:
        Copy.segments(
          "Sea-level pressure at Yokkaichi on Saturday 12 October: #{one(first)} hPa just after midnight, " <>
            "#{one(low)} hPa at #{clock(low_at)} JST, and #{one(last)} hPa at midnight."
        ),
      source: "#{pressure.credit}. Sea-level pressure every 10 minutes.",
      table: nil,
      notice: nil
    }
  end

  defp wind_record(mean, gust) do
    {gust_at, strongest} = mean_or_gust(gust)
    {mean_at, highest} = mean_or_gust(mean)

    %{
      id: "wind",
      title:
        Copy.segments(
          "The strongest gust at Yokkaichi, #{one(strongest)} m/s, came at #{clock(gust_at)}"
        ),
      summary:
        Copy.segments(
          "Wind at Yokkaichi on Saturday 12 October: the 10-minute mean peaked at #{one(highest)} m/s " <>
            "at #{clock(mean_at)} JST; the strongest gust in any 10 minutes was #{one(strongest)} m/s, " <>
            "at #{clock(gust_at)} JST."
        ),
      source: "#{gust.credit}. 10-minute mean wind; the peak gust in each 10 minutes.",
      table: nil,
      notice: nil
    }
  end

  defp mean_or_gust(series), do: series.points |> within(@saturday) |> Enum.max_by(&elem(&1, 1))

  # -- The Chikuma at Tategahana ----------------------------------------------

  defp river_record(river) do
    {record_at, record} = Enum.max_by(river.points, &elem(&1, 1))
    planned = threshold(river.thresholds, "planned high water level")

    %{
      id: "tategahana",
      title:
        Copy.segments(
          "At Tategahana the Chikuma rose past its planned high water level to a record #{format(record)} m, at #{clock(record_at)}"
        ),
      summary:
        Copy.segments(
          "The #{length(river.points)} levels stated in the MLIT flash report, in metres above the gauge zero: " <>
            "sparse readings, joined by straight lines, not a measured curve. " <>
            "The highest, #{format(record)} m, at #{clock(record_at)} JST on #{long_day(record_at)}. " <>
            "Planned high water level #{format(planned)} m."
        ),
      source: "#{river.credit}. Six stated readings; the report's hydrograph was not digitized.",
      planned: format(planned),
      table:
        for {at, level} <- river.points do
          %{time: day_clock(at), level: Copy.segments("#{format(level)} m")}
        end,
      notice: nil
    }
  end

  defp threshold(thresholds, prefix) do
    Enum.find_value(thresholds || [], fn
      %{"label" => label, "value_m" => value} ->
        if String.starts_with?(label, prefix), do: value

      _other ->
        nil
    end)
  end

  # -- The reconstructed lap ---------------------------------------------------

  defp lap_record(%{"trace" => trace} = lap) do
    [_t, slowest_s, _x, _z, _yaw, slowest_v | _] = Enum.min_by(trace["samples"], &Enum.at(&1, 5))

    %{
      id: "lap",
      title:
        Copy.segments(
          "A modelled #{lap_clock(lap["lap_time_s"])} lap: slowest at #{one(slowest_v * 3.6)} km/h, #{two(slowest_s / 1000)} km into the lap"
        ),
      summary:
        Copy.segments(
          "#{@lap_notice}. Speed along a #{one(trace["length_m"] / 1000)} km lap of the circuit's centreline " <>
            "in #{lap_clock(lap["lap_time_s"])}, the 2019 pole time, from a simple model of the track's shape, " <>
            "not from any car. The model is slowest #{two(slowest_s / 1000)} km into the lap, at #{one(slowest_v * 3.6)} km/h."
        ),
      source:
        "Reconstruction: a point-mass model along the OpenStreetMap centreline (© OpenStreetMap contributors), scaled to the 2019 pole time.",
      lap_time: lap_clock(lap["lap_time_s"]),
      table: nil,
      notice: @lap_notice
    }
  end

  defp lap_clock(seconds) do
    millis = round(seconds * 1000)
    minutes = div(millis, 60_000)
    rest = rem(millis, 60_000)

    "#{minutes}:#{rest |> div(1000) |> pad(2)}.#{rest |> rem(1000) |> pad(3)}"
  end

  # -- The timeline -------------------------------------------------------------

  defp timeline(events) do
    lost = Enum.filter(events, &(&1["disruption"] == 4))
    typhoons? = Enum.all?(lost, &(&1["title"] =~ "Typhoon"))
    years = lost |> Enum.map(&to_string(&1["date"]["year"])) |> join_and()

    %{
      kind: :timeline,
      id: "it-had-happened-before-timeline",
      title:
        Copy.segments(
          "#{String.capitalize(word(length(lost)))} race weekends at Suzuka lost a full day" <>
            if(typhoons?, do: " to a typhoon", else: "") <> ": #{years}"
        ),
      source:
        "Dates: Formula 1 results archive, the Japan Meteorological Agency and Honda Mobilityland's company history, each given as precisely as they confirm it. " <>
          "Disruption: our editorial rating of the disruption to the race weekend, 1 to 5; events that disrupted no race weekend are not rated. It never measures casualties.",
      key: "Disruption to the race weekend, our editorial rating, 1–5",
      scale: for({value, meaning} <- @scale, do: %{value: value, meaning: meaning}),
      first: events |> hd() |> get_in(["date", "year"]),
      last: events |> List.last() |> get_in(["date", "year"]),
      events: Enum.map(events, &event/1)
    }
  end

  defp event(event) do
    date = confirmed(event["date"], event["date_check"])
    rating = rated(event["disruption"])
    {from, to} = span(date)

    %{
      key: event["key"],
      title: event["title"],
      text: event["text"],
      date: date_label(date),
      datetime: datetime(date, from),
      precision: date["precision"],
      circa: date["circa"] == true,
      check: check(date["precision"], event["date_check"]),
      from: from,
      to: to,
      rating: rating,
      rating_text: rating && "Disruption #{rating} of 5: #{meaning(rating)}",
      rating_style: rating && "--rating: #{rating}"
    }
  end

  # A rating of 0 marks an event that was not a race weekend: it is not rated.
  defp rated(rating) when rating in 1..5, do: rating
  defp rated(_rating), do: nil

  # The date as precisely as the sources confirm it: a day only the month of
  # which is confirmed is printed as that month.
  defp confirmed(%{"precision" => "day"} = date, "month"), do: %{date | "precision" => "month"}

  defp confirmed(%{"precision" => precision} = date, "year") when precision in ~w(day month),
    do: %{date | "precision" => "year"}

  defp confirmed(date, _check), do: date

  defp date_label(%{"precision" => "day"} = date),
    do: circa(date) <> "#{date["day"]} #{month(date)} #{date["year"]}"

  defp date_label(%{"precision" => "month"} = date),
    do: circa(date) <> "#{month(date)} #{date["year"]}"

  defp date_label(date), do: circa(date) <> "#{date["year"]}"

  defp datetime(%{"precision" => "day"}, from), do: from
  defp datetime(%{"precision" => "month"}, from), do: binary_part(from, 0, 7)
  defp datetime(%{"year" => year}, _from), do: Integer.to_string(year)

  defp circa(%{"circa" => true}), do: "c. "
  defp circa(_date), do: ""

  defp month(date), do: Enum.at(@months, date["month"] - 1)

  # The interval a date covers, as ISO dates: a day, a month or a year.
  defp span(%{"precision" => "day", "year" => y, "month" => m, "day" => d}) do
    day = Date.new!(y, m, d) |> Date.to_iso8601()
    {day, day}
  end

  defp span(%{"precision" => "month", "year" => y, "month" => m}) do
    first = Date.new!(y, m, 1)
    {Date.to_iso8601(first), first |> Date.end_of_month() |> Date.to_iso8601()}
  end

  defp span(%{"year" => y}), do: {"#{y}-01-01", "#{y}-12-31"}

  # A date the sources listed do not confirm at all is printed as given, and
  # says so.
  defp check(_precision, "none"), do: "not confirmed by our sources"
  defp check(_precision, _check), do: nil

  defp meaning(rating) do
    case List.keyfind(@scale, rating, 0) do
      {_, meaning} -> meaning
      nil -> if rating == 1, do: "a minor schedule change", else: "a session delayed"
    end
  end

  defp join_and([one]), do: one
  defp join_and(list), do: Enum.join(Enum.drop(list, -1), ", ") <> " and " <> List.last(list)

  # -- Series -------------------------------------------------------------------

  defp series(fetch, key) do
    case fetch.(key) do
      %{"series" => %{"points" => points}} = entry ->
        %{
          credit: "Source: " <> strip_source(entry["credit"]),
          thresholds: entry["thresholds"],
          points: for([at, value] <- points, is_number(value), do: {at, value})
        }

      _other ->
        nil
    end
  end

  defp strip_source("Source: " <> credit), do: credit
  defp strip_source(credit), do: credit || ""

  defp within(points, {from, to}),
    do: Enum.filter(points, fn {at, _} -> at > from and at <= to end)

  defp total(series, window),
    do: series.points |> within(window) |> Enum.map(&elem(&1, 1)) |> Enum.sum()

  defp times(ratio) when ratio >= 2, do: "#{word(round(ratio))} times"
  defp times(_ratio), do: "more than"

  defp word(n) when n in 0..12, do: Enum.at(@numbers, n)
  defp word(n), do: Integer.to_string(n)

  # -- Formatting ---------------------------------------------------------------

  defp one(value), do: :erlang.float_to_binary(value / 1, decimals: 1)
  defp two(value), do: :erlang.float_to_binary(value / 1, decimals: 2)

  # A value as the dataset gives it, to the hundredth at most.
  defp format(value) when is_integer(value), do: Integer.to_string(value)

  defp format(value) do
    value |> Float.round(2) |> :erlang.float_to_binary([:short]) |> String.trim_trailing(".0")
  end

  defp jst(iso) do
    {:ok, at, 0} = DateTime.from_iso8601(iso)
    DateTime.add(at, 9 * 3600)
  end

  defp clock(iso) do
    at = jst(iso)
    "#{pad(at.hour, 2)}:#{pad(at.minute, 2)}"
  end

  defp day_clock(iso) do
    at = jst(iso)
    day = Enum.at(@days, Date.day_of_week(at) - 1)
    "#{day} #{at.day} #{Enum.at(@months, at.month - 1)}, #{clock(iso)}"
  end

  # "Sunday 13 October"
  defp long_day(iso), do: iso |> jst() |> Calendar.strftime("%A %-d %B")

  defp pad(n, width), do: n |> Integer.to_string() |> String.pad_leading(width, "0")
end

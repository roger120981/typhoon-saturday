defmodule TyphoonSaturday.Data.TimelineTest do
  @moduledoc """
  The story timeline. Every event date is a fuzzy-date field value, checked
  against the rules of `plugins/fuzzy-date-field/backend/field_plugin.ex`.
  """

  use ExUnit.Case, async: true

  alias TyphoonSaturday.Data.Timeline
  alias TyphoonSaturday.PluginShapes

  @timeline Timeline.build("data/raw")
  @events @timeline["events"]
  @by_id Map.new(@events, &{&1["id"], &1})

  test "every date is a stored fuzzy-date value with day, month or year precision" do
    for %{"id" => id, "date" => date} <- @events do
      assert PluginShapes.validate(:fuzzy_date, date, %{
               "allowed_precisions" => ~w(day month year)
             }) == :ok,
             id

      assert Map.keys(date) |> Enum.sort() == ~w(circa day month precision year), id
      assert date["circa"] == false, id
    end
  end

  test "holds the story's events with the requested precision" do
    expected = %{
      "kanogawa_typhoon" => {1958, 9, 26, "day"},
      "isewan_typhoon" => {1959, 9, 26, "day"},
      "circuit_proposed" => {1959, 12, nil, "month"},
      "circuit_designed" => {1962, nil, nil, "year"},
      "circuit_completed" => {1962, 9, 20, "day"},
      "first_f1_race" => {1987, 11, 1, "day"},
      "race_2004_ma_on" => {2004, 10, 10, "day"},
      "qualifying_2010_rain" => {2010, 10, 10, "day"},
      "race_2014_heavy_rain" => {2014, 10, 5, "day"},
      "saturday_cancelled_2019" => {2019, 10, 12, "day"},
      "qualifying_and_race_2019" => {2019, 10, 13, "day"},
      "race_2024_spring" => {2024, 4, 7, "day"}
    }

    assert Enum.sort(Map.keys(@by_id)) == Enum.sort(Map.keys(expected))

    for {id, {year, month, day, precision}} <- expected do
      assert @by_id[id]["date"] == %{
               "year" => year,
               "month" => month,
               "day" => day,
               "precision" => precision,
               "circa" => false
             },
             id
    end
  end

  test "is in chronological order" do
    keys =
      Enum.map(@events, &{&1["date"]["year"], &1["date"]["month"] || 0, &1["date"]["day"] || 0})

    assert keys == Enum.sort(keys)
  end

  test "titles and descriptions are short" do
    for event <- @events do
      assert String.length(event["title"]) <= 60, event["id"]
      assert String.length(event["description"]) <= 240, event["id"]
    end
  end

  test "each event says how far its listed sources confirm the date" do
    sources = Map.keys(@timeline["sources"])

    for event <- @events do
      assert event["date_check"] in ~w(day month none), event["id"]
      assert Enum.all?(event["sources"], &(&1 in sources)), event["id"]
      assert event["sources"] == [] == (event["date_check"] == "none"), event["id"]
    end

    unchecked = for %{"date_check" => "none", "id" => id} <- @events, do: id
    assert Enum.sort(unchecked) == ~w(circuit_designed circuit_proposed)
    assert @by_id["circuit_completed"]["date_check"] == "month"
    assert @by_id["first_f1_race"]["sources"] == ["f1_results", "operator_history"]
  end

  test "Grand Prix days are Sundays; the cancelled day of 2019 is a Saturday" do
    for id <- ~w(first_f1_race race_2004_ma_on qualifying_2010_rain race_2014_heavy_rain
                 qualifying_and_race_2019 race_2024_spring) do
      assert @by_id[id]["date"] |> to_date() |> Date.day_of_week() == 7, id
    end

    assert @by_id["saturday_cancelled_2019"]["date"] |> to_date() |> Date.day_of_week() == 6
  end

  test "the two historic typhoons carry the dates of their JMA disaster pages" do
    assert Timeline.jma_history_date("data/raw/jma/history/19580926.html") == ~D[1958-09-26]
    assert Timeline.jma_history_date("data/raw/jma/history/19590926.html") == ~D[1959-09-26]
    assert @by_id["kanogawa_typhoon"]["description"] =~ "888"
    assert @by_id["isewan_typhoon"]["description"] =~ "4,697"
  end

  test "the 2014 event states only that the FIA Accident Panel reported" do
    assert @by_id["race_2014_heavy_rain"]["description"] =~
             "FIA Accident Panel reported in December 2014"
  end

  defp to_date(%{"year" => y, "month" => m, "day" => d}), do: Date.new!(y, m, d)
end

defmodule TyphoonSaturday.Units.CopyTest do
  use ExUnit.Case, async: true

  alias TyphoonSaturday.Units.Copy

  @nbsp " "

  defp figures(text), do: for(%{kind: :figure} = s <- Copy.segments(text), do: s)
  defp joined(segments), do: Enum.map_join(segments, & &1.text)

  test "marks each number with a unit, keeping the measured original" do
    text =
      "The nearest weather station, at Yokkaichi, recorded 88.5 mm of rain that day " <>
        "and a strongest gust of 18.5 m/s."

    assert [
             %{kind: :text, text: "The nearest weather station, at Yokkaichi, recorded "},
             %{
               kind: :figure,
               text: "88.5 mm",
               value: "88.5",
               unit: "mm",
               original: "88.5#{@nbsp}mm",
               us: "3.48#{@nbsp}in",
               metric: nil
             },
             %{kind: :text, text: " of rain that day and a strongest gust of "},
             %{kind: :figure, value: "18.5", unit: "m/s", us: "41#{@nbsp}mph"},
             %{kind: :text, text: "."}
           ] = Copy.segments(text)
  end

  test "loses nothing: the segments put back together are the text" do
    text =
      "By that agency's one-minute measure, its strongest winds rose from about 110 km/h " <>
        "to about 295 km/h in a single day. At Hoyasu a levee gave way along some 70 m."

    assert joined(Copy.segments(text)) == text

    assert Enum.map(figures(text), &{&1.value, &1.unit}) == [
             {"110", "km/h"},
             {"295", "km/h"},
             {"70", "m"}
           ]
  end

  test "reads every figure of the story's copy" do
    text =
      "In Nagano, the Chikuma reached 12.46 m at the Tategahana gauge at 03:20 on Sunday, " <>
        "a record, and stayed above its planned high water level of 10.75 m. " <>
        "In the mountains at Hakone, 922.5 mm of rain fell. Central pressure 915 hPa. " <>
        "About 190 km to the south-east: 193 km and 192 km, good to about 10 km. " <>
        "The lap: 5.8 km along the centreline."

    assert Enum.map(figures(text), &{&1.value, &1.unit}) == [
             {"12.46", "m"},
             {"10.75", "m"},
             {"922.5", "mm"},
             {"915", "hPa"},
             {"190", "km"},
             {"193", "km"},
             {"192", "km"},
             {"10", "km"},
             {"5.8", "km"}
           ]
  end

  test "leaves times, years, lap times, counts and words alone" do
    for text <- [
          "Qualifying began at 10:00, and Vettel took pole with a lap of 1:27.064.",
          "In 2024 the Japanese Grand Prix moved to the spring, to 7 April.",
          "In Japan it was Typhoon No. 19 of the year.",
          "The toll: 91 dead and 3 missing. Levees failed in 142 places.",
          "The 2019 marathon ran 5 metres, 10 mmHg and 3 mph further."
        ] do
      assert [%{kind: :text, text: ^text}] = Copy.segments(text)
    end
  end

  test "takes a no-break space, no space, thousands separators and knots" do
    assert [%{value: "1250", unit: "km", original: "1,250#{@nbsp}km", text: "1,250 km"}] =
             figures("a track of 1,250 km")

    assert [%{value: "88.5", unit: "mm"}] = figures("88.5#{@nbsp}mm of rain")
    assert [%{value: "12", unit: "m"}] = figures("a 12m wall")

    assert [%{unit: "kt", us: "184#{@nbsp}mph", metric: "296#{@nbsp}km/h"}] =
             figures("winds of 160 kt")
  end

  test "an empty text has no segments" do
    assert Copy.segments("") == []
  end
end

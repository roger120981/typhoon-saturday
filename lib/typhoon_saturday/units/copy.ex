defmodule TyphoonSaturday.Units.Copy do
  @moduledoc """
  Finds the measured figures in a piece of the story's copy, so the page can
  show each one in the reader's units and keep its original at hand.

  `segments/1` splits plain text into text and figures. A figure is a number
  (`88.5`, `1,250`) followed, after an optional space or no-break space, by a
  unit `TyphoonSaturday.Units` reads: mm, m, km, km/h, m/s, hPa or kt. Times
  (`10:00`, `1:27.064`), years and counts carry no unit and stay text, and so
  does a unit that runs into a word (`5 metres`, `10 mmHg`).

  Nothing is lost: joining the segments' `text` gives back the copy.
  """

  alias TyphoonSaturday.Units

  # Longer units first, so "km/h" is not read as "km" and "mm" not as "m".
  @pattern ~r'(?<![\p{L}\p{N}.,:/])(\d{1,3}(?:,\d{3})+|\d+(?:\.\d+)?)(?:\.(\d+))?[ \x{00A0}]?(km/h|m/s|hPa|mm|km|kt|m)(?![\p{L}\p{N}/])'u

  @type segment ::
          %{kind: :text, text: String.t()}
          | %{
              kind: :figure,
              text: String.t(),
              value: String.t(),
              unit: String.t(),
              original: String.t(),
              us: String.t(),
              metric: String.t() | nil
            }

  @doc """
  Splits `text` into its text and its figures, in order. A figure's `value`
  is the number without thousands separators, for a `<data value>`.
  """
  @spec segments(String.t()) :: [segment()]
  def segments(""), do: []

  def segments(text) when is_binary(text) do
    {segments, rest_at} =
      @pattern
      |> Regex.scan(text, return: :index)
      |> Enum.flat_map_reduce(0, fn [{start, length}, number, fraction, {unit_at, unit_length}],
                                    position ->
        written = binary_part(text, elem(number, 0), number_length(number, fraction))
        unit = binary_part(text, unit_at, unit_length)
        figure = Units.figure(written, unit)

        segment =
          Map.merge(figure, %{
            kind: :figure,
            text: binary_part(text, start, length),
            value: String.replace(written, ",", "")
          })

        {text_segment(text, position, start) ++ [segment], start + length}
      end)

    segments ++ text_segment(text, rest_at, byte_size(text))
  end

  # A number followed by decimals in the second group (after a thousands
  # separator: "1,250.5") spans both.
  defp number_length({at, _length}, {fraction_at, fraction_length}) when fraction_at >= 0,
    do: fraction_at + fraction_length - at

  defp number_length({_at, length}, _fraction), do: length

  defp text_segment(_text, from, to) when from >= to, do: []

  defp text_segment(text, from, to),
    do: [%{kind: :text, text: binary_part(text, from, to - from)}]
end

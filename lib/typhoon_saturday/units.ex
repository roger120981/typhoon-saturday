defmodule TyphoonSaturday.Units do
  @moduledoc """
  Converts and formats the story's measured figures for a reader who reads
  US customary units or metric ones.

  The data stays as measured: rain in mm, heights in m, distances in km,
  speeds in km/h, m/s or knots, pressure in hPa. `figure/2` takes a figure as
  written (`"922.5"`, `"mm"`) and returns its original and its US customary
  equivalent; a figure in knots also gets km/h, since knots belong to neither
  system. `display/2` puts them together for a reader:

      iex> figure = TyphoonSaturday.Units.figure("922.5", "mm")
      iex> TyphoonSaturday.Units.display(figure, "us")
      "36.3 in (922.5 mm)"
      iex> TyphoonSaturday.Units.display(figure, "metric")
      "922.5 mm"

  A converted figure keeps the precision of its source: it is rounded to the
  place nearest the size of the source's last written digit, so `"10"` km,
  good to a kilometre, reads as 6 mi and `"190"` km as 118 mi. It keeps at
  least one significant figure and at most three, within the decimals each
  unit is usually given to; pressure in inHg always has two decimals. Number
  and unit are joined by a no-break space.

  `assets/js/units.js` is the same module for the browser. Both run the cases
  in `test/fixtures/units/figures.json`, so they cannot drift apart.
  """

  @nbsp " "

  # Each unit's size in its dimension's base unit (m, m/s, Pa).
  @units %{
    "mm" => {:length, 0.001},
    "m" => {:length, 1.0},
    "km" => {:length, 1000.0},
    "in" => {:length, 0.0254},
    "ft" => {:length, 0.3048},
    "mi" => {:length, 1609.344},
    "nmi" => {:length, 1852.0},
    "m/s" => {:speed, 1.0},
    "km/h" => {:speed, 1000 / 3600},
    "mph" => {:speed, 0.44704},
    "kt" => {:speed, 1852 / 3600},
    "hPa" => {:pressure, 100.0},
    "inHg" => {:pressure, 3386.389}
  }

  # The US customary unit a measured unit is read in, and for knots the
  # metric one as well.
  @us %{
    "mm" => "in",
    "m" => "ft",
    "km" => "mi",
    "km/h" => "mph",
    "m/s" => "mph",
    "hPa" => "inHg",
    "kt" => "mph"
  }
  @metric %{"kt" => "km/h"}

  # The most decimals a converted value shows, or a fixed number of decimals.
  @decimals %{
    "in" => 2,
    "ft" => 1,
    "mi" => 1,
    "mph" => 0,
    "km/h" => 0,
    "inHg" => {:fixed, 2}
  }
  @max_significant 3

  @typedoc """
  A measured figure: `value` as a number, `unit` as measured, `original` as
  written, `us` in US customary units, and `metric` in metric units when the
  original is in neither system (knots), else `nil`.
  """
  @type figure :: %{
          value: number(),
          unit: String.t(),
          original: String.t(),
          us: String.t(),
          metric: String.t() | nil
        }

  @doc "The units `figure/2` reads."
  @spec measured_units() :: [String.t()]
  def measured_units, do: Map.keys(@us)

  @doc """
  Reads a figure written as `text` (`"1,250"`, `"12.46"`) in `unit`.
  Raises `ArgumentError` for a unit it does not read.
  """
  @spec figure(String.t(), String.t()) :: figure()
  def figure(text, unit) do
    us_unit = Map.get(@us, unit) || raise ArgumentError, "unknown unit #{inspect(unit)}"
    text = String.trim(text)
    value = parse!(text)
    places = decimal_places(text)

    %{
      value: value,
      unit: unit,
      original: text <> @nbsp <> unit,
      us: converted(value, places, unit, us_unit),
      metric:
        case @metric[unit] do
          nil -> nil
          metric_unit -> converted(value, places, unit, metric_unit)
        end
    }
  end

  @doc """
  The figure as a reader of `"us"` or `"metric"` units reads it. The measured
  original is always there: first for metric readers, in parentheses for US
  readers; a figure in knots shows them its US or metric equivalent.
  """
  @spec display(figure(), String.t()) :: String.t()
  def display(%{metric: nil} = figure, "us"), do: "#{figure.us} (#{figure.original})"
  def display(%{metric: nil} = figure, "metric"), do: figure.original
  def display(figure, "us"), do: "#{figure.original} (#{figure.us})"
  def display(figure, "metric"), do: "#{figure.original} (#{figure.metric})"

  @doc """
  Converts `value` from one unit to another of the same dimension. Raises
  `ArgumentError` for an unknown unit or a change of dimension.
  """
  @spec convert(number(), String.t(), String.t()) :: float()
  def convert(value, from, to) do
    {dimension, from_size} = unit!(from)

    case unit!(to) do
      {^dimension, to_size} -> value * from_size / to_size
      _other -> raise ArgumentError, "cannot convert #{from} to #{to}"
    end
  end

  @doc """
  Formats `value`, converted into `unit`, to the place nearest `resolution`,
  the size of the source's last written digit in `unit`, with at least one
  and at most three significant figures, within the unit's decimals, and
  with thousands separators.
  """
  @spec format(number(), number(), String.t()) :: String.t()
  def format(value, resolution, unit) do
    decimals =
      case Map.get(@decimals, unit, 1) do
        {:fixed, decimals} ->
          decimals

        max_decimals ->
          nearest = -round(:math.log10(resolution))

          nearest
          |> max(decimals_for(value, 1))
          |> min(decimals_for(value, @max_significant))
          |> min(max_decimals)
      end

    format_decimals(value, decimals)
  end

  @doc """
  The decimal places of a number as written: `"190"` has none, `"0.50"` two.
  """
  @spec decimal_places(String.t()) :: non_neg_integer()
  def decimal_places(text) do
    case String.split(text, ".", parts: 2) do
      [_whole, fraction] -> fraction |> String.replace(~r/[^0-9]/, "") |> String.length()
      [_whole] -> 0
    end
  end

  defp converted(value, places, from, to) do
    resolution = convert(:math.pow(10, -places), from, to)
    format(convert(value, from, to), resolution, to) <> @nbsp <> to
  end

  # The decimals that keep `significant` figures; negative to round to tens,
  # hundreds and so on. A value that rounds up into the next power of ten
  # gets one decimal fewer, so it keeps the same count.
  defp decimals_for(value, _significant) when value == 0, do: 0

  defp decimals_for(value, significant) do
    magnitude = value |> abs() |> :math.log10() |> floor()
    decimals = significant - 1 - magnitude

    if abs(scaled(value, decimals)) >= :math.pow(10, significant),
      do: decimals - 1,
      else: decimals
  end

  defp scaled(value, decimals) when decimals >= 0, do: round(value * :math.pow(10, decimals))
  defp scaled(value, decimals), do: round(value / :math.pow(10, -decimals))

  defp format_decimals(value, decimals) when decimals <= 0 do
    whole = scaled(value, decimals) * round(:math.pow(10, -decimals))
    group(Integer.to_string(whole))
  end

  defp format_decimals(value, decimals) do
    scaled = scaled(value, decimals)
    unit = round(:math.pow(10, decimals))
    fraction = scaled |> rem(unit) |> Integer.to_string() |> String.pad_leading(decimals, "0")
    group(Integer.to_string(div(scaled, unit))) <> "." <> fraction
  end

  defp group(digits) do
    digits
    |> String.reverse()
    |> String.to_charlist()
    |> Enum.chunk_every(3)
    |> Enum.join(",")
    |> String.reverse()
  end

  defp parse!(text) do
    number = String.replace(text, ",", "")

    case Integer.parse(number) do
      {integer, ""} ->
        integer

      _other ->
        case Float.parse(number) do
          {float, ""} -> float
          _other -> raise ArgumentError, "not a number: #{inspect(text)}"
        end
    end
  end

  defp unit!(unit),
    do: Map.get(@units, unit) || raise(ArgumentError, "unknown unit #{inspect(unit)}")
end

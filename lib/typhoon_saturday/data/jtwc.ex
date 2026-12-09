defmodule TyphoonSaturday.Data.Jtwc do
  @moduledoc """
  Reader for a JTWC best-track file in ATCF b-deck format (`bwpNNYYYY.dat`).

  A b-deck has one line per synoptic time and wind-radius threshold: a fix
  with 34, 50 and 64 kt radii appears on three lines that repeat its position
  and intensity. `parse/1` merges them into one fix per time. Winds are 1-minute
  sustained, in knots; radii are nautical miles per quadrant `[ne, se, sw, nw]`.

  Columns used (0-based, comma separated): 0 basin, 1 cyclone number, 2 time `YYYYMMDDHH`, 6 latitude
  (`158N`, tenths of a degree), 7 longitude (`1646E`), 8 maximum wind (kt),
  9 minimum sea-level pressure (hPa, 0 when missing), 10 JTWC status code,
  11 radius threshold (kt), 12 radius code (`NEQ` = quadrants), 13..16 radii,
  27 storm name.
  """

  @type fix :: %{
          storm_id: String.t(),
          time: DateTime.t(),
          lat: float(),
          lng: float(),
          wind_kt: non_neg_integer(),
          pressure_mb: pos_integer() | nil,
          status: String.t(),
          name: String.t(),
          radii: %{optional(34 | 50 | 64) => [non_neg_integer()]}
        }

  @doc "Parses b-deck text into one fix per time, in file order."
  @spec parse(String.t()) :: [fix()]
  def parse(text) do
    text
    |> String.split(["\r\n", "\n"], trim: true)
    |> Enum.map(&parse_line/1)
    |> Enum.chunk_by(& &1.dtg)
    |> Enum.map(&merge/1)
  end

  @doc "Turns `158N` / `1646E` style coordinates into signed degrees."
  @spec parse_coordinate(String.t()) :: float()
  def parse_coordinate(text) do
    {digits, hemisphere} = String.split_at(String.trim(text), -1)
    value = String.to_integer(digits) / 10
    if hemisphere in ["S", "W"], do: -value, else: value
  end

  defp parse_line(line) do
    f = line |> String.split(",") |> Enum.map(&String.trim/1)
    threshold = int(Enum.at(f, 11))

    %{
      storm_id: Enum.at(f, 0) <> Enum.at(f, 1) <> String.slice(Enum.at(f, 2), 0, 4),
      dtg: Enum.at(f, 2),
      time: parse_dtg(Enum.at(f, 2)),
      lat: parse_coordinate(Enum.at(f, 6)),
      lng: parse_coordinate(Enum.at(f, 7)),
      wind_kt: int(Enum.at(f, 8)),
      pressure_mb: positive_or_nil(int(Enum.at(f, 9))),
      status: Enum.at(f, 10),
      name: Enum.at(f, 27, ""),
      radius:
        if(threshold in [34, 50, 64] and Enum.at(f, 12) == "NEQ",
          do: {threshold, Enum.map(13..16, &int(Enum.at(f, &1)))}
        )
    }
  end

  defp merge([first | _] = lines) do
    shared = &Map.take(&1, [:lat, :lng, :wind_kt, :pressure_mb, :status])

    unless Enum.all?(lines, &(shared.(&1) == shared.(first))) do
      raise ArgumentError, "b-deck lines for #{first.dtg} disagree on position or intensity"
    end

    radii = for %{radius: {threshold, quadrants}} <- lines, into: %{}, do: {threshold, quadrants}

    first
    |> Map.drop([:dtg, :radius])
    |> Map.put(:radii, radii)
  end

  defp parse_dtg(<<y::binary-4, m::binary-2, d::binary-2, h::binary-2>>) do
    {:ok, date} = Date.new(String.to_integer(y), String.to_integer(m), String.to_integer(d))
    DateTime.new!(date, Time.new!(String.to_integer(h), 0, 0), "Etc/UTC")
  end

  defp int(""), do: 0
  defp int(nil), do: 0
  defp int(text), do: String.to_integer(text)

  defp positive_or_nil(n) when n > 0, do: n
  defp positive_or_nil(_n), do: nil
end

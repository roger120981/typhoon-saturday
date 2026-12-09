defmodule TyphoonSaturday.Data.JmaBestTrack do
  @moduledoc """
  Reader for the RSMC Tokyo (JMA) best-track text format (`bst_all.txt`).

  Each storm starts with a header line (`66666 ...`) followed by fixed-column
  data lines. Winds are 10-minute sustained, in knots, and are not comparable
  with JTWC's 1-minute winds. Columns (1-based):

    * header: 7-10 international number, 13-15 number of data lines,
      31-50 name, 65-72 date of the latest revision
    * data: 1-8 time `YYMMDDHH` (UTC), 14 grade, 16-18 latitude and 20-23
      longitude (tenths of a degree), 25-28 central pressure (hPa), 34-36
      maximum sustained wind (kt), 42 / 43-46 / 48-51 direction, longest and
      shortest 50 kt radius (nm), 53 / 54-57 / 59-62 the same for 30 kt, and
      72 `#` when landfall or passage over Japan happened within one hour
      after the time of the line.

  Grades: 2 tropical depression, 3 tropical storm, 4 severe tropical storm,
  5 typhoon, 6 extratropical cyclone, 7 just entering the area, 9 tropical
  storm or stronger.
  """

  @directions %{
    "1" => "NE",
    "2" => "E",
    "3" => "SE",
    "4" => "S",
    "5" => "SW",
    "6" => "W",
    "7" => "NW",
    "8" => "N",
    "9" => "symmetric"
  }

  @doc "Parses the header and data lines of one storm."
  @spec parse(String.t()) :: %{header: map(), records: [map()]}
  def parse(text) do
    [header | lines] = String.split(text, ["\r\n", "\n"], trim: true)
    %{header: parse_header(header), records: Enum.map(lines, &parse_record/1)}
  end

  defp parse_header(line) do
    line = pad(line)

    %{
      international_number: col(line, 7, 10),
      data_lines: String.to_integer(col(line, 13, 15)),
      name: col(line, 31, 50),
      revised:
        Date.from_iso8601!(
          Regex.replace(~r/(\d{4})(\d\d)(\d\d)/, col(line, 65, 72), "\\1-\\2-\\3")
        )
    }
  end

  defp parse_record(line) do
    line = pad(line)

    %{
      time: parse_time(col(line, 1, 8)),
      grade: String.to_integer(col(line, 14, 14)),
      lat: String.to_integer(col(line, 16, 18)) / 10,
      lng: String.to_integer(col(line, 20, 23)) / 10,
      pressure_hpa: String.to_integer(col(line, 25, 28)),
      wind_kt: positive_or_nil(col(line, 34, 36)),
      radius_50kt_nm: radius(col(line, 42, 42), col(line, 43, 46), col(line, 48, 51)),
      radius_30kt_nm: radius(col(line, 53, 53), col(line, 54, 57), col(line, 59, 62)),
      landfall_indicator: col(line, 72, 72) == "#"
    }
  end

  defp parse_time(<<yy::binary-2, mm::binary-2, dd::binary-2, hh::binary-2>>) do
    yy = String.to_integer(yy)
    year = if yy >= 51, do: 1900 + yy, else: 2000 + yy
    date = Date.new!(year, String.to_integer(mm), String.to_integer(dd))
    DateTime.new!(date, Time.new!(String.to_integer(hh), 0, 0), "Etc/UTC")
  end

  defp radius("", _longest, _shortest), do: nil

  defp radius(direction, longest, shortest) do
    case {String.to_integer(longest), String.to_integer(shortest)} do
      {0, 0} ->
        nil

      {long, short} ->
        %{direction: Map.fetch!(@directions, direction), longest: long, shortest: short}
    end
  end

  defp positive_or_nil(""), do: nil

  defp positive_or_nil(text) do
    case String.to_integer(text) do
      0 -> nil
      n -> n
    end
  end

  defp col(line, from, to), do: line |> binary_part(from - 1, to - from + 1) |> String.trim()

  defp pad(line), do: String.pad_trailing(line, 80)
end

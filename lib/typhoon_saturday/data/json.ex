defmodule TyphoonSaturday.Data.Json do
  @moduledoc """
  Deterministic, diff-friendly JSON for the prepared data files.

  Object keys are sorted and indented by two spaces; an array whose items are
  all scalars stays on one line, any other array puts one item per line. Whole
  floats are written as `1000.0` (never `1.0e3`) and `-0.0` as `0.0`, so the
  same value always encodes to the same bytes.
  """

  @doc "Encodes `value` followed by a newline."
  @spec encode!(term()) :: String.t()
  def encode!(value), do: IO.iodata_to_binary([encode(value, 0), ?\n])

  defp encode(map, _indent) when map_size(map) == 0, do: "{}"

  defp encode(map, indent) when is_map(map) do
    inner = indent + 2

    pairs =
      map
      |> Enum.map(fn {key, value} -> {to_string(key), value} end)
      |> Enum.sort_by(&elem(&1, 0))
      |> Enum.map_intersperse(",\n", fn {key, value} ->
        [pad(inner), Jason.encode!(key), ": ", encode(value, inner)]
      end)

    ["{\n", pairs, ?\n, pad(indent), ?}]
  end

  defp encode([], _indent), do: "[]"

  defp encode(list, indent) when is_list(list) do
    if Enum.all?(list, &scalar?/1) do
      [?[, Enum.map_intersperse(list, ", ", &scalar/1), ?]]
    else
      inner = indent + 2
      items = Enum.map_intersperse(list, ",\n", &[pad(inner), encode(&1, inner)])
      ["[\n", items, ?\n, pad(indent), ?]]
    end
  end

  defp encode(value, _indent), do: scalar(value)

  defp scalar?(value), do: not is_map(value) and not is_list(value)

  defp scalar(value) when is_float(value) do
    cond do
      value == 0 -> "0.0"
      value == Float.round(value) and abs(value) < 1.0e15 -> "#{trunc(value)}.0"
      true -> Jason.encode!(value)
    end
  end

  defp scalar(value), do: Jason.encode!(value)

  defp pad(n), do: :binary.copy(" ", n)
end

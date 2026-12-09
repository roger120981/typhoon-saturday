defmodule TyphoonSaturday.CMS.Entry do
  @moduledoc """
  One entry the loader wants in the CMS: its content type, its `key` (unique
  within the type), the values of its fields and its relations, by key.

  `relations` maps a relation field of the type to the keys of the entries it
  points at, in order: `%{"series" => ["hakone_rain_10min"]}`.

  `seed_hash` is part of `data`: the SHA-256 of everything else the entry
  carries. The CMS normalizes some values when it stores them, so the loader
  compares hashes, not values, to tell whether an entry changed.
  """

  alias TyphoonSaturday.Data.Json

  @enforce_keys [:type, :key, :data]
  defstruct [:type, :key, :data, relations: %{}]

  @type t :: %__MODULE__{
          type: String.t(),
          key: String.t(),
          data: map(),
          relations: %{String.t() => [String.t()]}
        }

  @doc "The hash of the entry's values (without `seed_hash`) and relations."
  @spec hash(t()) :: String.t()
  def hash(%__MODULE__{data: data, relations: relations}) do
    payload = %{"data" => Map.delete(data, "seed_hash"), "relations" => relations}
    :crypto.hash(:sha256, Json.encode!(payload)) |> Base.encode16(case: :lower)
  end

  @doc "Stores the entry's hash in its `seed_hash` value."
  @spec with_hash(t()) :: t()
  def with_hash(%__MODULE__{} = entry) do
    %{entry | data: Map.put(entry.data, "seed_hash", hash(entry))}
  end

  @doc "Size of the entry's `data` as the CMS measures it: encoded JSON bytes."
  @spec data_bytes(t()) :: non_neg_integer()
  def data_bytes(%__MODULE__{data: data}), do: byte_size(Jason.encode!(data))
end

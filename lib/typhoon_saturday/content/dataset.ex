defmodule TyphoonSaturday.Content.Dataset do
  @moduledoc """
  A JSON document served at `/data/<key>.json`: its encoded `body` and a
  strong `etag` derived from it.
  """

  @enforce_keys [:key, :type, :body, :etag]
  defstruct [:key, :type, :title, :body, :etag]

  @type t :: %__MODULE__{
          key: String.t(),
          type: String.t(),
          title: String.t() | nil,
          body: binary(),
          etag: String.t()
        }

  @doc "Encodes `value` and tags it."
  @spec new(String.t(), String.t(), String.t() | nil, term()) :: t()
  def new(key, type, title, value) do
    body = Jason.encode!(value)
    hash = :crypto.hash(:sha256, body) |> Base.encode16(case: :lower) |> binary_part(0, 32)
    %__MODULE__{key: key, type: type, title: title, body: body, etag: ~s("#{hash}")}
  end
end

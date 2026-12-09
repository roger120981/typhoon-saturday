defmodule TyphoonSaturday.Content.Story do
  @moduledoc """
  The story: its title, dek and byline, the notices shown with it, the
  credits of its sources and its chapters in reading order.

  Each credit is `%{name, credit, licence, url}`; `licence` and `url` may be
  nil, and a `url` is always `https`.
  """

  alias TyphoonSaturday.Content.Chapter

  @enforce_keys [:title, :dek, :chapters]
  defstruct [:title, :dek, :chapters, byline: nil, notices: [], credits: []]

  @type credit :: %{
          name: String.t(),
          credit: String.t(),
          licence: String.t() | nil,
          url: String.t() | nil
        }

  @type t :: %__MODULE__{
          title: String.t(),
          dek: String.t(),
          byline: String.t() | nil,
          notices: [String.t()],
          credits: [credit()],
          chapters: [Chapter.t()]
        }
end

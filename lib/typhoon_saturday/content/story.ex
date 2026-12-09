defmodule TyphoonSaturday.Content.Story do
  @moduledoc "The story: its title, its dek and its chapters in reading order."

  alias TyphoonSaturday.Content.Chapter

  @enforce_keys [:title, :dek, :chapters]
  defstruct [:title, :dek, :chapters]

  @type t :: %__MODULE__{
          title: String.t(),
          dek: String.t(),
          chapters: [Chapter.t()]
        }
end

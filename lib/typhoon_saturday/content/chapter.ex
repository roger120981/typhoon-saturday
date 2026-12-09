defmodule TyphoonSaturday.Content.Chapter do
  @moduledoc """
  One chapter of the story.

  `id` is a slug, used as the section's HTML id. `accent` is a `#rrggbb`
  color. `camera` is where the map goes when the chapter becomes active, see
  `t:TyphoonSaturday.Content.camera/0`.
  """

  @enforce_keys [:id, :title, :body, :accent, :camera]
  defstruct [:id, :title, :body, :accent, :camera]

  @type t :: %__MODULE__{
          id: String.t(),
          title: String.t(),
          body: String.t(),
          accent: String.t(),
          camera: TyphoonSaturday.Content.camera()
        }
end

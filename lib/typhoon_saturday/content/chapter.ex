defmodule TyphoonSaturday.Content.Chapter do
  @moduledoc """
  One chapter of the story.

  `id` is a slug, used as the section's HTML id. `paragraphs` is the copy,
  plain text. `accent` is a `#rrggbb` color. `camera` is where the map goes
  when the chapter becomes active, see `t:TyphoonSaturday.Content.camera/0`.

  `datasets`, `events` and `shots` are the keys of what the chapter shows:
  datasets served at `/data/<key>.json`, and the keys of entries in the
  `timeline` and `shots` datasets.

  `narration` is the chapter's recording and its transcript, one cue per
  sentence with its start and end in seconds, or nil.
  """

  @enforce_keys [:id, :title, :paragraphs, :accent, :camera]
  defstruct [
    :id,
    :title,
    :paragraphs,
    :accent,
    :camera,
    datasets: [],
    events: [],
    shots: [],
    narration: nil
  ]

  @type cue :: %{start: float(), end: float(), text: String.t()}

  @type t :: %__MODULE__{
          id: String.t(),
          title: String.t(),
          paragraphs: [String.t()],
          accent: String.t(),
          camera: TyphoonSaturday.Content.camera(),
          datasets: [String.t()],
          events: [String.t()],
          shots: [String.t()],
          narration: %{media_url: String.t(), cues: [cue()]} | nil
        }
end

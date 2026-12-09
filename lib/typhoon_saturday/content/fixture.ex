defmodule TyphoonSaturday.Content.Fixture do
  @moduledoc """
  Placeholder content, hard-coded, for building the story before the CMS
  holds the real text. The cameras are plausible; the text is not final.
  """

  @behaviour TyphoonSaturday.Content

  alias TyphoonSaturday.Content.Chapter
  alias TyphoonSaturday.Content.Story

  @suzuka [136.5327, 34.8437]

  @impl TyphoonSaturday.Content
  def story do
    %Story{
      title: "The Weekend the Typhoon Took Saturday",
      dek:
        "Typhoon Hagibis, the 2019 Japanese Grand Prix at Suzuka, " <>
          "and the day of the race weekend that never happened.",
      chapters: chapters()
    }
  end

  @impl TyphoonSaturday.Content
  def dataset(_key), do: :error

  defp chapters do
    [
      %Chapter{
        id: "a-storm-the-size-of-a-country",
        title: "A storm the size of a country",
        paragraphs: [
          "Placeholder. The storm forms over the western Pacific and grows " <>
            "until its clouds would cover most of Japan."
        ],
        accent: "#7aa2f7",
        camera: camera([142.0, 24.0], 3.4, 0, 0, 3000, "fly")
      },
      %Chapter{
        id: "friday-the-call",
        title: "Friday: the call",
        paragraphs: [
          "Placeholder. With the forecast closing in, the organisers decide " <>
            "that nothing will run at Suzuka on Saturday."
        ],
        accent: "#e0af68",
        camera: camera(@suzuka, 10.5, 0, 0, 4000, "fly")
      },
      %Chapter{
        id: "saturday-the-empty-circuit",
        title: "Saturday: the empty circuit",
        paragraphs: [
          "Placeholder. The paddock is locked down while the storm reaches " <>
            "the coast to the east, near the Izu Peninsula."
        ],
        accent: "#9ece6a",
        camera: camera([138.95, 34.85], 8.2, 20, 0, 3500, "fly")
      },
      %Chapter{
        id: "where-the-storm-landed",
        title: "Where the storm landed",
        paragraphs: [
          "Placeholder. Inland, rivers rise through the night; in Nagano " <>
            "the Chikuma breaks its banks."
        ],
        accent: "#f7768e",
        camera: camera([138.25, 36.65], 9.0, 30, -15, 3500, "fly")
      },
      %Chapter{
        id: "sunday-ten-o-clock",
        title: "Sunday, 10:00",
        paragraphs: [
          "Placeholder. Qualifying runs on race morning, a few hours " <>
            "before the start."
        ],
        accent: "#bb9af7",
        camera: camera(@suzuka, 14.5, 55, -35, 4000, "fly")
      },
      %Chapter{
        id: "it-had-happened-before",
        title: "It had happened before",
        paragraphs: [
          "Placeholder. A typhoon had already taken a Saturday at Suzuka, " <>
            "and the weekend was rearranged the same way."
        ],
        accent: "#2ac3de",
        camera: camera([137.5, 36.5], 4.6, 0, 0, 3000, "ease")
      },
      %Chapter{
        id: "credits-and-method",
        title: "Credits and method",
        paragraphs: [
          "Placeholder. Sources, data, and how the maps and timelines " <>
            "in this story were made."
        ],
        accent: "#a9b1d6",
        camera: camera([137.5, 36.5], 4.6, 0, 0, 0, "jump")
      }
    ]
  end

  defp camera(center, zoom, pitch, bearing, duration_ms, mode) do
    %{
      "center" => center,
      "zoom" => zoom,
      "pitch" => pitch,
      "bearing" => bearing,
      "duration_ms" => duration_ms,
      "mode" => mode
    }
  end
end

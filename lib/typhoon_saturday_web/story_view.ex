defmodule TyphoonSaturdayWeb.StoryView do
  @moduledoc """
  Prepares the story for the page's template, on the server.

  Hologram renders the template again in the browser after each action, so
  everything the template shows is worked out here, once: each paragraph
  and notice split into text and measured figures (`TyphoonSaturday.Units.Copy`),
  each figure with its US customary equivalent; each chapter's camera as JSON
  for the browser; each chapter's accent, as the stylesheet takes it, and
  its number; each narration's length and cues as text.

  The cover's camera and the race weekend's day scale are the chart's own,
  not the story's content: the cover frames the storm on Thursday 10 October
  with Suzuka to its north-west, and the day scale rules Thursday to Sunday
  with Saturday struck.
  """

  alias TyphoonSaturday.Content
  alias TyphoonSaturday.Content.Story
  alias TyphoonSaturday.Units.Copy
  alias TyphoonSaturdayWeb.Records

  @cover_camera %{
    "center" => [139.4, 27.6],
    "zoom" => 5.05,
    "pitch" => 0,
    "bearing" => 0,
    "duration_ms" => 3000,
    "mode" => "ease"
  }

  @days [
    {"Thu 10", "2019-10-10", false},
    {"Fri 11", "2019-10-11", false},
    {"Sat 12", "2019-10-12", true},
    {"Sun 13", "2019-10-13", false}
  ]

  @doc "The camera the chart opens on, as a chapter's camera is written."
  def cover_camera, do: @cover_camera

  @doc """
  Everything the template iterates over. `fetch` returns a dataset's
  decoded value by key, or nil; by default it reads `TyphoonSaturday.Content`.
  """
  @spec build(Story.t(), (String.t() -> map() | nil)) :: map()
  def build(%Story{} = story, fetch \\ &dataset/1) do
    %{
      cover: %{
        title: story.title,
        dek: story.dek,
        byline: story.byline,
        notice: story.notices |> List.first() |> segments(),
        camera: Jason.encode!(@cover_camera)
      },
      chapters:
        story.chapters
        |> Enum.with_index(1)
        |> Enum.map(fn {chapter, n} ->
          chapter
          |> chapter(fetch)
          |> Map.put(:kicker, "Chapter #{n} of #{length(story.chapters)}")
        end),
      rings_note: Records.rings_note(fetch),
      notices: Enum.map(story.notices, &segments/1),
      credits: story.credits,
      days: for({label, date, struck} <- @days, do: %{label: label, date: date, struck: struck})
    }
  end

  defp chapter(chapter, fetch) do
    [lead | rest] = Enum.map(chapter.paragraphs, &segments/1)

    %{
      id: chapter.id,
      heading_id: chapter.id <> "-title",
      title: chapter.title,
      # The content checks the accent is a `#rrggbb` colour; the stylesheet
      # brings it into the page's palette (`assets/css/app.css`).
      style: "--accent: " <> chapter.accent,
      camera: Jason.encode!(chapter.camera),
      lead: [lead],
      blocks: Records.blocks(chapter.id, rest, fetch),
      narration: narration(chapter.narration)
    }
  end

  defp dataset(key) do
    case Content.dataset(key) do
      {:ok, dataset} -> Jason.decode!(dataset.body)
      :error -> nil
    end
  end

  defp narration(nil), do: nil

  defp narration(%{media_url: url, cues: cues}) do
    %{
      media_url: url,
      length: cues |> List.last() |> Map.fetch!(:end) |> clock(),
      cues:
        for cue <- cues do
          %{start: seconds(cue.start), end: seconds(cue.end), text: cue.text <> " "}
        end
    }
  end

  defp segments(nil), do: nil
  defp segments(text), do: Copy.segments(text)

  defp seconds(value), do: Float.to_string(value / 1)

  defp clock(seconds) do
    total = round(seconds)
    "#{div(total, 60)}:#{total |> rem(60) |> Integer.to_string() |> String.pad_leading(2, "0")}"
  end
end

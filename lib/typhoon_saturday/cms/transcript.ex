defmodule TyphoonSaturday.CMS.Transcript do
  @moduledoc """
  Builds a chapter's narration as a transcript-field value from the sentence
  cues of its recording (`data/narration/cues.json`): language `en`, one
  speaker, one segment per cue, and the path the app serves the recording at.
  """

  @narrator %{"id" => "narrator", "name" => "Narrator", "role" => nil}
  @source "The story's narration script, read with a synthetic voice"

  @doc """
  `cues` is one recording's entry in the cues file:
  `%{"duration" => seconds, "cues" => [%{"start", "end", "text"}]}`.

  Raises `ArgumentError` when the cues overlap, run backwards or have no text,
  since the CMS would refuse them.
  """
  @spec from_cues(map(), String.t()) :: map()
  def from_cues(%{"cues" => [_ | _] = cues}, media_url) do
    segments =
      cues
      |> Enum.map_reduce(0, fn cue, previous_end ->
        segment = segment!(cue, previous_end)
        {segment, segment["end"]}
      end)
      |> elem(0)

    %{
      "language" => "en",
      "media_url" => media_url,
      "speakers" => [@narrator],
      "segments" => segments,
      "source" => @source,
      "source_url" => nil,
      "license" => nil
    }
  end

  def from_cues(_cues, _media_url), do: raise(ArgumentError, "a transcript needs cues")

  defp segment!(%{"start" => start, "end" => stop, "text" => text}, previous_end)
       when is_number(start) and is_number(stop) and is_binary(text) do
    cond do
      String.trim(text) == "" -> raise ArgumentError, "cue at #{start} s has no text"
      start < previous_end -> raise ArgumentError, "cue at #{start} s overlaps the one before"
      stop <= start -> raise ArgumentError, "cue at #{start} s ends before it starts"
      true -> %{"start" => start, "end" => stop, "speaker" => "narrator", "text" => text}
    end
  end

  defp segment!(cue, _previous_end), do: raise(ArgumentError, "malformed cue #{inspect(cue)}")
end

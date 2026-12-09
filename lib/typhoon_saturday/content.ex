defmodule TyphoonSaturday.Content do
  @moduledoc """
  The boundary the story's content comes through.

  An adapter implements this behaviour and returns the whole story. Which
  adapter is used is configuration, so a CMS-backed adapter can replace the
  placeholder fixture without the page changing:

      config :typhoon_saturday, TyphoonSaturday.Content,
        adapter: TyphoonSaturday.Content.Fixture

  Everything an adapter returns is rendered into the public page and held in
  the page's client-side state, so it must carry no credentials.
  """

  alias TyphoonSaturday.Content.Story

  @typedoc """
  A chapter's map camera, shaped exactly as the CMS's map-camera value:

      %{
        "center" => [lng, lat],
        "zoom" => zoom,
        "pitch" => pitch,
        "bearing" => bearing,
        "duration_ms" => milliseconds,
        "mode" => "fly" | "ease" | "jump"
      }
  """
  @type camera :: %{required(String.t()) => term()}

  @doc "Returns the story with its chapters, in reading order."
  @callback story() :: Story.t()

  @doc "Returns the story from the configured adapter."
  @spec story() :: Story.t()
  def story, do: adapter().story()

  defp adapter do
    :typhoon_saturday
    |> Application.fetch_env!(__MODULE__)
    |> Keyword.fetch!(:adapter)
  end
end

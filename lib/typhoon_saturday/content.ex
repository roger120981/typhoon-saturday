defmodule TyphoonSaturday.Content do
  @moduledoc """
  The boundary the story's content comes through.

  An adapter implements this behaviour: it returns the whole story and the
  JSON datasets served at `/data/<key>.json`. Which adapter is used is
  configuration, so the page never knows where its content comes from:

      config :typhoon_saturday, TyphoonSaturday.Content,
        adapter: TyphoonSaturday.Content.Snapshot

    * `TyphoonSaturday.Content.Snapshot` - the content bundled with the app
      in `priv/cms/snapshot.json`;
    * `TyphoonSaturday.Content.CMS` - the headless CMS, cached, falling
      back to the snapshot (selected in `config/runtime.exs` when `CMS_URL`
      is set);
    * `TyphoonSaturday.Content.Fixture` - hard-coded placeholder content.

  Everything an adapter returns is rendered into the public page, held in
  the page's client-side state or served as is, so it must carry no
  credentials.
  """

  alias TyphoonSaturday.Content.Dataset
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

  @doc "Returns the dataset served at `/data/<key>.json`, `index` included."
  @callback dataset(key :: String.t()) :: {:ok, Dataset.t()} | :error

  @doc "Asks for fresh content, without waiting for it."
  @callback refresh() :: :ok

  @doc "Processes the adapter needs, started under the application's supervisor."
  @callback children() :: [Supervisor.child_spec() | module() | {module(), term()}]

  @optional_callbacks refresh: 0, children: 0

  @doc "Returns the story from the configured adapter."
  @spec story() :: Story.t()
  def story, do: adapter().story()

  @doc "Returns a dataset from the configured adapter."
  @spec dataset(String.t()) :: {:ok, Dataset.t()} | :error
  def dataset(key), do: adapter().dataset(key)

  @doc """
  Asks the configured adapter for fresh content; `{:error, :unsupported}`
  when its content cannot change.
  """
  @spec refresh() :: :ok | {:error, :unsupported}
  def refresh, do: call_optional(:refresh, {:error, :unsupported})

  @doc "The processes the configured adapter needs."
  @spec children() :: list()
  def children, do: call_optional(:children, [])

  defp call_optional(fun, default) do
    adapter = adapter()

    if Code.ensure_loaded?(adapter) and function_exported?(adapter, fun, 0),
      do: apply(adapter, fun, []),
      else: default
  end

  defp adapter do
    :typhoon_saturday
    |> Application.fetch_env!(__MODULE__)
    |> Keyword.fetch!(:adapter)
  end
end

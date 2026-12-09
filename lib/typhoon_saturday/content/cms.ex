defmodule TyphoonSaturday.Content.CMS do
  @moduledoc """
  Content from the headless CMS, read server-side with a read-only API key.

  The content is cached by `TyphoonSaturday.Content.CMS.Cache`, which starts
  with the bundled snapshot, fetches the CMS's published entries right away
  and again once they are older than the TTL, keeps serving the last good
  content when the CMS fails or answers with content the page cannot use,
  and refreshes early when a signed webhook says the content changed
  (`POST /cms/refresh`).

  Configured in `config/runtime.exs` from the environment:

      config :typhoon_saturday, TyphoonSaturday.Content.CMS,
        url: "https://cms.example.org",
        read_key: "cms_...",
        ttl_seconds: 300

  The key stays on the server: requests to the CMS are made here, and the
  page and `/data` only ever see the mapped content.
  """

  @behaviour TyphoonSaturday.Content

  alias TyphoonSaturday.CMS.Client
  alias TyphoonSaturday.CMS.Model
  alias TyphoonSaturday.Content.CMS.Cache
  alias TyphoonSaturday.Content.Mapper

  @impl TyphoonSaturday.Content
  def story, do: Cache.story(Cache)

  @impl TyphoonSaturday.Content
  def dataset(key), do: Cache.dataset(Cache, key)

  @impl TyphoonSaturday.Content
  def refresh, do: Cache.refresh(Cache)

  @impl TyphoonSaturday.Content
  def children do
    config = Application.get_env(:typhoon_saturday, __MODULE__, [])
    client = Client.new(Keyword.fetch!(config, :url), Keyword.fetch!(config, :read_key))

    [
      {Cache,
       name: Cache,
       fetch: fn -> fetch(client) end,
       ttl_ms: Keyword.get(config, :ttl_seconds, 300) * 1000}
    ]
  end

  @doc "Fetches and maps the CMS's published content."
  @spec fetch(Client.t()) :: {:ok, Mapper.Bundle.t()} | {:error, String.t()}
  def fetch(client) do
    with {:ok, entries} <- fetch_entries(client) do
      case Mapper.bundle(entries) do
        {:ok, bundle} -> {:ok, bundle}
        {:error, message} -> {:error, "the CMS's content cannot be used: #{message}"}
      end
    end
  end

  @doc "The CMS's published entries of every type of the story's model."
  @spec fetch_entries(Client.t()) :: {:ok, %{String.t() => [map()]}} | {:error, String.t()}
  def fetch_entries(client) do
    Enum.reduce_while(Model.api_ids(), {:ok, %{}}, fn type, {:ok, acc} ->
      case Client.list(client, "/content-types/#{type}/entries", depth: 0) do
        {:ok, entries} ->
          {:cont, {:ok, Map.put(acc, type, entries)}}

        {:error, error} ->
          {:halt, {:error, "could not list #{type} entries: #{Exception.message(error)}"}}
      end
    end)
  end
end

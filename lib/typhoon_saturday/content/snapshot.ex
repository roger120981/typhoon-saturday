defmodule TyphoonSaturday.Content.Snapshot do
  @moduledoc """
  The story's content bundled with the app, in `priv/cms/snapshot.json`.

  The file holds the CMS's published entries by content type, shaped as the
  CMS's REST API lists them, and goes through the same
  `TyphoonSaturday.Content.Mapper` as live CMS content. It is the content of
  development and test, the content of production when no CMS is
  configured, and the CMS adapter's fallback until the CMS answers.

  `mix cms.snapshot` writes it from the seed (the same entries
  `mix cms.load` puts in the CMS), or from the CMS itself with
  `--from-cms`. Entries from the seed get ids of the form
  `seed:<type>:<key>`.
  """

  @behaviour TyphoonSaturday.Content

  alias TyphoonSaturday.CMS.Entry
  alias TyphoonSaturday.CMS.Model
  alias TyphoonSaturday.Content.Mapper
  alias TyphoonSaturday.Data.Json

  @format 1

  @impl TyphoonSaturday.Content
  def story, do: bundle().story

  @impl TyphoonSaturday.Content
  def dataset(key), do: Map.fetch(bundle().datasets, key)

  @doc "The mapped snapshot, read once and kept in `:persistent_term`."
  @spec bundle() :: Mapper.Bundle.t()
  def bundle do
    case :persistent_term.get(__MODULE__, nil) do
      nil ->
        bundle = load!(path())
        :persistent_term.put(__MODULE__, bundle)
        bundle

      bundle ->
        bundle
    end
  end

  @doc "Where the snapshot lives in the application's priv directory."
  @spec path() :: Path.t()
  def path, do: Application.app_dir(:typhoon_saturday, "priv/cms/snapshot.json")

  @doc "Reads and maps a snapshot file; raises when it is missing or invalid."
  @spec load!(Path.t()) :: Mapper.Bundle.t()
  def load!(path) do
    %{"format" => @format, "entries" => entries} = path |> File.read!() |> Jason.decode!()

    case Mapper.bundle(entries) do
      {:ok, bundle} -> bundle
      {:error, message} -> raise ArgumentError, "invalid content snapshot #{path}: #{message}"
    end
  end

  @doc "A snapshot of the seed's entries, as the CMS would list them once loaded."
  @spec from_seed([Entry.t()]) :: map()
  def from_seed(entries) do
    by_type =
      entries
      |> Enum.group_by(& &1.type)
      |> Map.new(fn {type, list} -> {type, Enum.map(list, &seed_entry/1)} end)

    %{"format" => @format, "source" => "seed", "entries" => by_type}
  end

  defp seed_entry(%Entry{} = entry) do
    relations =
      Map.new(entry.relations, fn {field, keys} ->
        target = Model.field(entry.type, field).target
        {field, Enum.map(keys, &%{"id" => seed_id(target, &1), "status" => "published"})}
      end)

    %{
      "id" => seed_id(entry.type, entry.key),
      "status" => "published",
      "data" => entry.data,
      "relations" => relations
    }
  end

  defp seed_id(type, key), do: "seed:#{type}:#{key}"

  @doc """
  A snapshot of entries fetched from the CMS (`%{type => [entry]}`), keeping
  only what the mapper reads, so it does not change with view counts or
  timestamps.
  """
  @spec from_cms(%{String.t() => [map()]}) :: map()
  def from_cms(entries) do
    by_type =
      Map.new(entries, fn {type, list} ->
        kept =
          list
          |> Enum.map(fn e ->
            relations =
              Map.new(e["relations"] || %{}, fn {field, related} ->
                {field, Enum.map(List.wrap(related), &Map.take(&1, ["id", "status"]))}
              end)

            e |> Map.take(["id", "status", "data"]) |> Map.put("relations", relations)
          end)
          |> Enum.sort_by(&{&1["data"]["key"], &1["id"]})

        {type, kept}
      end)

    %{"format" => @format, "source" => "cms", "entries" => by_type}
  end

  @doc "Encodes a snapshot deterministically (sorted keys, one item per line)."
  @spec encode(map()) :: String.t()
  def encode(snapshot), do: Json.encode!(snapshot)
end

defmodule TyphoonSaturday.CMS.Loader do
  @moduledoc """
  Puts the story's content model and entries into the CMS, idempotently.

    1. Every entry is checked against the CMS's entry size cap before any
       request is made.
    2. Missing content types and fields are created (this needs a key with
       the `admin` scope; existing fields are never changed).
    3. Entries are matched to the CMS's by `key`. New ones are created,
       those whose `seed_hash` changed are updated, and every one is left
       published. Entries that did not change are not touched, so edits made
       in the admin to them survive; an entry whose seed changes is
       overwritten with the seed's values.

  Relations are sent as CMS ids, which is why datasets load before the
  chapters that point at them (`TyphoonSaturday.CMS.Model.api_ids/0`).
  """

  alias TyphoonSaturday.CMS.Client
  alias TyphoonSaturday.CMS.Entry
  alias TyphoonSaturday.CMS.Model
  alias TyphoonSaturday.CMS.Plan
  alias TyphoonSaturday.CMS.Seed

  @max_entry_bytes 1_000_000
  @statuses ~w(published draft archived)

  @doc "The CMS's default cap on the encoded size of an entry's data, in bytes."
  def max_entry_bytes, do: @max_entry_bytes

  @doc """
  Loads the entries into the CMS behind `client`.

  Options: `:entries` (default: `TyphoonSaturday.CMS.Seed.entries/0`),
  `:dry_run` (plan against the CMS, write nothing), `:force` (update every
  entry), `:say` (a function receiving progress lines).
  """
  @spec run(Client.t(), keyword()) :: {:ok, map()} | {:error, String.t()}
  def run(client, opts \\ []) do
    entries = Keyword.get_lazy(opts, :entries, &Seed.entries/0)
    dry_run? = Keyword.get(opts, :dry_run, false)
    say = Keyword.get(opts, :say, &IO.puts/1)

    with :ok <- check_sizes(entries),
         {:ok, body} <- fetch(Client.get(client, "/content-types"), "list content types"),
         remote_types = body["data"] || [],
         schema = Plan.schema(remote_types),
         :ok <- check_conflicts(schema),
         {:ok, type_ids} <- apply_schema(client, schema, remote_types, dry_run?, say),
         {:ok, index} <- remote_index(client, Map.keys(type_ids)),
         {:ok, ops} <- Plan.entries(entries, index, Keyword.get(opts, :force, false)) do
      result =
        if dry_run?,
          do: :ok,
          else: apply_entries(client, ops, ids_from_index(index), say)

      with :ok <- result do
        report = report(schema, ops, entries)
        say.(summary(report, dry_run?))
        {:ok, report}
      end
    end
  end

  @doc "The plan for an empty CMS, without any request (`mix cms.load --dry-run` without a CMS)."
  @spec plan_offline([Entry.t()]) :: map()
  def plan_offline(entries) do
    {:ok, ops} = Plan.entries(entries, %{}, false)
    report(Plan.schema([]), ops, entries)
  end

  @doc "A short human summary of a report."
  @spec summary(map(), boolean()) :: String.t()
  def summary(report, dry_run?) do
    verb = if dry_run?, do: "would", else: "did"

    types =
      for type <- Model.api_ids(), counts = report.entries[type], counts != nil do
        "  #{String.pad_trailing(type, 15)} #{counts.total} #{if counts.total == 1, do: "entry", else: "entries"}: " <>
          "#{counts.create} create, #{counts.update} update, #{counts.publish} publish, #{counts.skip} unchanged"
      end

    {type, key, bytes} = report.largest

    Enum.join(
      [
        "Content model: #{verb} create #{report.schema.create_types} content types and #{report.schema.create_fields} fields."
        | types
      ] ++
        [
          "Largest entry: #{type} #{key}, #{bytes} bytes (cap #{@max_entry_bytes}).",
          "Total: #{report.total} entries."
        ],
      "\n"
    )
  end

  # -- checks -------------------------------------------------------------------

  defp check_sizes(entries) do
    case Enum.find(entries, &(Entry.data_bytes(&1) > @max_entry_bytes)) do
      nil ->
        :ok

      e ->
        {:error,
         "#{e.type} #{e.key} is #{Entry.data_bytes(e)} bytes, over the CMS's #{@max_entry_bytes}-byte entry cap"}
    end
  end

  defp check_conflicts(%{conflicts: []}), do: :ok

  defp check_conflicts(%{conflicts: conflicts}) do
    {:error,
     "the CMS's content model differs from the story's; fix these fields in the admin first:\n  " <>
       Enum.join(conflicts, "\n  ")}
  end

  # -- schema -------------------------------------------------------------------

  # In a dry run, types that would be created have no id and no entries yet.
  defp apply_schema(_client, _schema, remote_types, true = _dry_run?, _say),
    do: {:ok, type_ids(remote_types)}

  defp apply_schema(_client, %{create_types: [], create_fields: []}, remote_types, false, _say),
    do: {:ok, type_ids(remote_types)}

  defp apply_schema(client, schema, _remote_types, false, say) do
    with :ok <- each(schema.create_types, &create_type(client, &1, say)),
         {:ok, body} <- fetch(Client.get(client, "/content-types"), "list content types"),
         ids = type_ids(body["data"] || []),
         :ok <- each(schema.create_fields, &create_field(client, &1, ids, say)) do
      {:ok, ids}
    end
  end

  # CMS ids of the model's types that exist in the CMS.
  defp type_ids(remote_types) do
    for %{"api_id" => api_id, "id" => id} <- remote_types, api_id in Model.api_ids(), into: %{} do
      {api_id, id}
    end
  end

  defp create_type(client, type, say) do
    say.("Creating content type #{type}")

    client
    |> Client.post("/content-types", Model.type_body(type))
    |> schema_result("create content type #{type}")
  end

  defp create_field(client, {type, field}, ids, say) do
    say.("Creating field #{type}.#{field.name} (#{field.type})")

    client
    |> Client.post("/content-types/#{type}/fields", Model.field_body(field, ids))
    |> schema_result("create field #{type}.#{field.name}")
  end

  defp schema_result({:ok, _body}, _what), do: :ok

  defp schema_result({:error, %Client.Error{status: 403} = error}, what) do
    {:error,
     "could not #{what}: #{Exception.message(error)}. The CMS lacks part of the story's content model; " <>
       "creating it needs a key with the admin scope, or create it in the admin (docs/content-model.md)"}
  end

  defp schema_result(result, what), do: fetch(result, what) |> then(&elem_ok/1)

  # -- entries ------------------------------------------------------------------

  # `%{type => %{key => [%{id, status, hash}]}}` for the types that exist.
  defp remote_index(client, types) do
    Enum.reduce_while(types, {:ok, %{}}, fn type, {:ok, index} ->
      case list_type(client, type) do
        {:ok, by_key} -> {:cont, {:ok, Map.put(index, type, by_key)}}
        error -> {:halt, error}
      end
    end)
  end

  defp list_type(client, type) do
    Enum.reduce_while(@statuses, {:ok, %{}}, fn status, {:ok, acc} ->
      params = [status: status, fields: "key,seed_hash", depth: 0]

      case fetch(
             Client.list(client, "/content-types/#{type}/entries", params),
             "list #{status} #{type} entries"
           ) do
        {:ok, items} ->
          acc =
            Enum.reduce(items, acc, fn item, acc ->
              row = %{
                id: item["id"],
                status: item["status"] || status,
                hash: item["data"]["seed_hash"]
              }

              Map.update(acc, item["data"]["key"], [row], &(&1 ++ [row]))
            end)

          {:cont, {:ok, acc}}

        {:error, message} ->
          {:halt, {:error, message <> scope_hint(status)}}
      end
    end)
  end

  defp scope_hint("published"), do: ""
  defp scope_hint(_status), do: " (listing drafts needs a key with the write scope)"

  defp ids_from_index(index) do
    for {type, by_key} <- index, {key, [row | _]} <- by_key, into: %{}, do: {{type, key}, row.id}
  end

  defp apply_entries(client, ops, ids, say) do
    Enum.reduce_while(ops, {:ok, ids}, fn op, {:ok, ids} ->
      case apply_op(client, op, ids, say) do
        {:ok, ids} -> {:cont, {:ok, ids}}
        error -> {:halt, error}
      end
    end)
    |> elem_ok()
  end

  defp apply_op(_client, {:skip, _entry, _id}, ids, _say), do: {:ok, ids}

  defp apply_op(client, {:publish, entry, id}, ids, say) do
    say.("Publishing #{entry.type} #{entry.key}")
    with :ok <- publish(client, entry, id), do: {:ok, ids}
  end

  defp apply_op(client, {:create, entry}, ids, say) do
    say.("Creating #{entry.type} #{entry.key}")

    with {:ok, relations} <- relation_ids(entry, ids),
         {:ok, body} <-
           fetch(
             Client.post(client, entries_path(entry), %{
               "data" => entry.data,
               "relations" => relations
             }),
             "create #{entry.type} #{entry.key}"
           ),
         id = body["data"]["id"],
         :ok <- publish(client, entry, id) do
      {:ok, Map.put(ids, {entry.type, entry.key}, id)}
    end
  end

  defp apply_op(client, {:update, entry, id, publish?}, ids, say) do
    say.("Updating #{entry.type} #{entry.key}")

    # Values the seed no longer has are cleared.
    cleared =
      for f <- Model.fields(entry.type), f.type != "relation", into: %{}, do: {f.name, nil}

    with {:ok, relations} <- relation_ids(entry, ids),
         {:ok, _body} <-
           fetch(
             Client.patch(client, entries_path(entry) <> "/" <> id, %{
               "data" => Map.merge(cleared, entry.data),
               "relations" => relations
             }),
             "update #{entry.type} #{entry.key}"
           ),
         :ok <- if(publish?, do: publish(client, entry, id), else: :ok) do
      {:ok, ids}
    end
  end

  defp publish(client, entry, id) do
    client
    |> Client.post(entries_path(entry) <> "/" <> id <> "/publish", %{})
    |> fetch("publish #{entry.type} #{entry.key}")
    |> elem_ok()
  end

  defp relation_ids(%Entry{type: type, key: key, relations: relations}, ids) do
    Enum.reduce_while(relations, {:ok, %{}}, fn {field, keys}, {:ok, acc} ->
      target = Model.field(type, field).target

      case Enum.split_with(keys, &Map.has_key?(ids, {target, &1})) do
        {found, []} ->
          {:cont, {:ok, Map.put(acc, field, Enum.map(found, &Map.fetch!(ids, {target, &1})))}}

        {_found, [missing | _]} ->
          {:halt,
           {:error,
            "#{type} #{key}.#{field} points at #{target} #{missing}, which is not in the CMS"}}
      end
    end)
  end

  defp entries_path(%Entry{type: type}), do: "/content-types/#{type}/entries"

  # -- report -------------------------------------------------------------------

  defp report(schema, ops, entries) do
    counts =
      Enum.reduce(ops, %{}, fn op, acc ->
        entry = elem(op, 1)
        zero = %{total: 0, create: 0, update: 0, publish: 0, skip: 0}

        Map.update(acc, entry.type, bump(zero, elem(op, 0)), &bump(&1, elem(op, 0)))
      end)

    largest =
      entries
      |> Enum.map(&{&1.type, &1.key, Entry.data_bytes(&1)})
      |> Enum.max_by(&elem(&1, 2), fn -> {"-", "-", 0} end)

    %{
      schema: %{
        create_types: length(schema.create_types),
        create_fields: length(schema.create_fields),
        conflicts: schema.conflicts
      },
      entries: counts,
      largest: largest,
      total: length(entries)
    }
  end

  defp bump(counts, kind), do: %{counts | :total => counts.total + 1, kind => counts[kind] + 1}

  # -- helpers ------------------------------------------------------------------

  defp each(items, fun) do
    Enum.reduce_while(items, :ok, fn item, :ok ->
      case fun.(item) do
        :ok -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  defp fetch({:ok, body}, _what), do: {:ok, body}

  defp fetch({:error, error}, what),
    do: {:error, "could not #{what}: #{Exception.message(error)}"}

  defp elem_ok({:ok, _}), do: :ok
  defp elem_ok(:ok), do: :ok
  defp elem_ok({:error, _} = error), do: error
end

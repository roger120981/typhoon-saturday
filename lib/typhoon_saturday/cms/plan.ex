defmodule TyphoonSaturday.CMS.Plan do
  @moduledoc """
  What the loader has to do, worked out from what the CMS already holds. Pure,
  so a plan can be printed (`mix cms.load --dry-run`) and tested without a CMS.
  """

  alias TyphoonSaturday.CMS.Entry
  alias TyphoonSaturday.CMS.Model

  @type schema_plan :: %{
          create_types: [String.t()],
          create_fields: [{String.t(), map()}],
          conflicts: [String.t()]
        }

  @type entry_op ::
          {:create, Entry.t()}
          | {:update, Entry.t(), String.t(), boolean()}
          | {:publish, Entry.t(), String.t()}
          | {:skip, Entry.t(), String.t()}

  @typedoc "Remote entries by type and key: `%{type => %{key => [%{id, status, hash}]}}`."
  @type remote_index :: %{String.t() => %{String.t() => [map()]}}

  @doc """
  The content types and fields to create, given the CMS's content types as
  `GET /api/v1/content-types` lists them. Existing fields are never changed:
  a field whose type differs is reported as a conflict.
  """
  @spec schema([map()]) :: schema_plan()
  def schema(remote_types) do
    remote =
      Map.new(
        remote_types,
        &{&1["api_id"], Map.new(&1["fields"] || [], fn f -> {f["name"], f} end)}
      )

    Enum.reduce(Model.api_ids(), %{create_types: [], create_fields: [], conflicts: []}, fn type,
                                                                                           plan ->
      case Map.fetch(remote, type) do
        :error ->
          %{
            plan
            | create_types: plan.create_types ++ [type],
              create_fields: plan.create_fields ++ Enum.map(Model.fields(type), &{type, &1})
          }

        {:ok, remote_fields} ->
          Enum.reduce(Model.fields(type), plan, &plan_field(type, &1, remote_fields, &2))
      end
    end)
  end

  defp plan_field(type, field, remote_fields, plan) do
    case Map.fetch(remote_fields, field.name) do
      :error ->
        %{plan | create_fields: plan.create_fields ++ [{type, field}]}

      {:ok, %{"field_type" => remote_type}} when remote_type == field.type ->
        plan

      {:ok, %{"field_type" => remote_type}} ->
        conflict =
          "#{type}.#{field.name} is #{inspect(remote_type)} in the CMS, the model wants #{inspect(field.type)}"

        %{plan | conflicts: plan.conflicts ++ [conflict]}
    end
  end

  @doc """
  One operation per desired entry, in the entries' order. An entry is updated
  when its `seed_hash` differs from the remote one (or always with `force?`)
  and published unless it already is.
  """
  @spec entries([Entry.t()], remote_index(), boolean()) ::
          {:ok, [entry_op()]} | {:error, String.t()}
  def entries(desired, remote_index, force?) do
    Enum.reduce_while(desired, {:ok, []}, fn entry, {:ok, ops} ->
      case get_in(remote_index, [entry.type, entry.key]) || [] do
        [] ->
          {:cont, {:ok, [{:create, entry} | ops]}}

        [remote] ->
          {:cont, {:ok, [op(entry, remote, force?) | ops]}}

        [_, _ | _] = many ->
          ids = Enum.map_join(many, ", ", & &1.id)

          {:halt,
           {:error,
            "#{entry.type} #{entry.key} is held by several CMS entries (#{ids}); remove all but one"}}
      end
    end)
    |> case do
      {:ok, ops} -> {:ok, Enum.reverse(ops)}
      error -> error
    end
  end

  defp op(entry, %{id: id, status: status, hash: hash}, force?) do
    live? = status == "published"

    cond do
      force? or hash != entry.data["seed_hash"] -> {:update, entry, id, not live?}
      live? -> {:skip, entry, id}
      true -> {:publish, entry, id}
    end
  end
end

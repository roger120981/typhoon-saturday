defmodule TyphoonSaturday.CMS.PlanTest do
  use ExUnit.Case, async: true

  alias TyphoonSaturday.CMS.Entry
  alias TyphoonSaturday.CMS.Model
  alias TyphoonSaturday.CMS.Plan

  describe "schema/1" do
    test "creates every type and field when the CMS holds none" do
      plan = Plan.schema([])

      assert plan.create_types == Model.api_ids()

      assert length(plan.create_fields) ==
               Enum.sum(Enum.map(Model.api_ids(), &length(Model.fields(&1))))

      assert plan.conflicts == []
    end

    test "creates only what is missing" do
      remote = remote_types() |> drop_field("chapter", "accent")
      plan = Plan.schema(remote)

      assert plan.create_types == []
      assert [{"chapter", %{name: "accent"}}] = plan.create_fields
    end

    test "never changes a field whose type differs, and reports it" do
      remote =
        update_in(
          remote_types(),
          [Access.filter(&(&1["api_id"] == "chapter")), "fields"],
          fn fields ->
            Enum.map(fields, fn
              %{"name" => "accent"} = f -> %{f | "field_type" => "string"}
              f -> f
            end)
          end
        )

      plan = Plan.schema(remote)

      assert plan.create_fields == []
      assert [conflict] = plan.conflicts
      assert conflict =~ "chapter.accent"
    end
  end

  describe "entries/3" do
    setup do
      %{a: entry("series", "a"), b: entry("series", "b"), c: entry("series", "c")}
    end

    test "creates and publishes what the CMS does not hold", %{a: a} do
      assert {:ok, [{:create, ^a}]} = Plan.entries([a], %{}, false)
    end

    test "skips a published entry with the same hash", %{a: a} do
      remote = index([{"series", "a", "id-a", "published", a.data["seed_hash"]}])
      assert {:ok, [{:skip, ^a, "id-a"}]} = Plan.entries([a], remote, false)
    end

    test "publishes a draft that is otherwise up to date", %{a: a} do
      remote = index([{"series", "a", "id-a", "draft", a.data["seed_hash"]}])
      assert {:ok, [{:publish, ^a, "id-a"}]} = Plan.entries([a], remote, false)
    end

    test "updates an entry whose hash differs, and publishes it when it is not live",
         %{a: a, b: b} do
      remote =
        index([
          {"series", "a", "id-a", "published", "old"},
          {"series", "b", "id-b", "archived", "old"}
        ])

      assert {:ok, [{:update, ^a, "id-a", false}, {:update, ^b, "id-b", true}]} =
               Plan.entries([a, b], remote, false)
    end

    test "force updates entries that are up to date", %{a: a} do
      remote = index([{"series", "a", "id-a", "published", a.data["seed_hash"]}])
      assert {:ok, [{:update, ^a, "id-a", false}]} = Plan.entries([a], remote, true)
    end

    test "refuses to guess between two remote entries with the same key", %{a: a} do
      remote =
        index([
          {"series", "a", "id-1", "published", "x"},
          {"series", "a", "id-2", "draft", "x"}
        ])

      assert {:error, message} = Plan.entries([a], remote, false)
      assert message =~ "series a"
    end
  end

  defp entry(type, key) do
    Entry.with_hash(%Entry{
      type: type,
      key: key,
      data: %{"key" => key, "title" => key},
      relations: %{}
    })
  end

  defp index(rows) do
    Enum.reduce(rows, %{}, fn {type, key, id, status, hash}, acc ->
      update_in(
        acc,
        [Access.key(type, %{}), Access.key(key, [])],
        &(&1 ++ [%{id: id, status: status, hash: hash}])
      )
    end)
  end

  defp remote_types do
    for type <- Model.api_ids() do
      %{
        "id" => "#{type}-id",
        "api_id" => type,
        "fields" =>
          for(
            f <- Model.fields(type),
            do: %{"id" => "#{type}-#{f.name}", "name" => f.name, "field_type" => f.type}
          )
      }
    end
  end

  defp drop_field(types, type, name) do
    Enum.map(types, fn
      %{"api_id" => ^type} = t ->
        %{t | "fields" => Enum.reject(t["fields"], &(&1["name"] == name))}

      t ->
        t
    end)
  end
end

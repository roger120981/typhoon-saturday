defmodule TyphoonSaturday.CMS.ModelTest do
  use ExUnit.Case, async: true

  alias TyphoonSaturday.CMS.Model
  alias TyphoonSaturday.PluginFields

  @plugins_dir System.get_env(
                 "CMS_PLUGINS_DIR",
                 Path.expand("../../../../headless-cms/plugins", __DIR__)
               )

  test "uses all ten field plugins" do
    used =
      for type <- Model.api_ids(), field <- Model.fields(type), uniq: true, do: field.type

    plugin_types = Map.keys(PluginFields.shapes())

    assert Enum.sort(plugin_types -- (plugin_types -- used)) == Enum.sort(plugin_types)
  end

  test "lists the types in load order, datasets before the chapters that point at them" do
    assert Model.api_ids() ==
             ~w(storm_track series map_layer lap shot timeline_event chapter story)

    for type <- Model.api_ids(), field <- Model.fields(type), field.type == "relation" do
      assert Enum.find_index(Model.api_ids(), &(&1 == field.target)) <
               Enum.find_index(Model.api_ids(), &(&1 == type)),
             "#{type}.#{field.name} points at #{field.target}, which loads later"
    end
  end

  test "every type has a required unique key and a seed hash" do
    for type <- Model.api_ids() do
      assert %{type: "string", required: true, unique: true} = Model.field(type, "key")
      assert %{type: "string", required: false} = Model.field(type, "seed_hash")
      assert type =~ ~r/\A[a-z0-9][a-z0-9_-]*\z/
    end
  end

  test "relation fields name a cardinality the CMS accepts" do
    relations =
      for type <- Model.api_ids(),
          field <- Model.fields(type),
          field.type == "relation",
          do: field

    assert relations != []

    for field <- relations do
      assert field.cardinality in ~w(many_to_one many_to_many)
      assert field.target in Model.api_ids()
    end
  end

  test "builds the CMS request bodies for a type and its fields" do
    assert %{"api_id" => "chapter", "name" => "Chapter", "plural" => "Chapters"} =
             Model.type_body("chapter")

    assert %{"name" => "accent", "field_type" => "color_picker", "required" => true} =
             Model.field_body(Model.field("chapter", "accent"), %{})

    lap = Model.field("chapter", "lap")

    assert %{
             "field_type" => "relation",
             "config" => %{
               "targetContentTypeId" => "lap-type-id",
               "relationType" => "many_to_one",
               "displayField" => "title"
             }
           } = Model.field_body(lap, %{"lap" => "lap-type-id"})
  end

  if File.dir?(@plugins_dir) do
    test "plugin field configs only use keys of the plugin's config schema" do
      for type <- Model.api_ids(),
          field <- Model.fields(type),
          Map.has_key?(PluginFields.shapes(), field.type) do
        manifest = plugin_manifest(field.type)
        allowed = Map.keys(manifest["config_schema"]["properties"])

        assert Map.keys(field.config) -- allowed == [],
               "#{type}.#{field.name} config #{inspect(field.config)} has keys outside #{inspect(allowed)}"
      end
    end
  end

  defp plugin_manifest(name) do
    @plugins_dir
    |> Path.join("*/plugin.json")
    |> Path.wildcard()
    |> Enum.map(&(&1 |> File.read!() |> Jason.decode!()))
    |> Enum.find(&(&1["name"] == name))
  end
end

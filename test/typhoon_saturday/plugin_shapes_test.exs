defmodule TyphoonSaturday.PluginShapesTest do
  @moduledoc """
  Holds `TyphoonSaturday.PluginShapes` to the CMS plugins' own fixtures
  (`plugins/<plugin>/fixtures/{valid,invalid}/*.json` in the headless CMS
  repository), so the re-implemented rules cannot drift from the validators
  they copy. The CMS checkout is looked up at `CMS_PLUGINS_DIR`, by default
  `../headless-cms/plugins`; without it these tests are skipped.
  """

  use ExUnit.Case, async: true

  alias TyphoonSaturday.PluginShapes

  @plugins_dir System.get_env(
                 "CMS_PLUGINS_DIR",
                 Path.expand("../../../headless-cms/plugins", __DIR__)
               )

  @plugins %{
    storm_track: "storm-track-field",
    time_series: "time-series-field",
    geojson: "geojson-field",
    lap_trace: "lap-trace-field",
    fuzzy_date: "fuzzy-date-field"
  }

  if File.dir?(@plugins_dir) do
    for {type, plugin} <- @plugins, kind <- ~w(valid invalid) do
      files = Path.wildcard(Path.join([@plugins_dir, plugin, "fixtures", kind, "*.json"]))

      test "#{plugin}/backend/field_plugin.ex rules agree with its #{kind} fixtures" do
        refute Enum.empty?(unquote(files))

        for file <- unquote(files) do
          fixture = file |> File.read!() |> Jason.decode!()

          result =
            PluginShapes.validate(unquote(type), fixture["value"], fixture["config"] || %{})

          case unquote(kind) do
            "valid" ->
              assert result == :ok, "#{Path.basename(file)}: #{inspect(result)}"

              if normalized = fixture["normalized"] do
                assert PluginShapes.validate(unquote(type), normalized, fixture["config"] || %{}) ==
                         :ok
              end

            "invalid" ->
              assert match?({:error, _}, result), "#{Path.basename(file)} should be rejected"
          end
        end
      end
    end
  else
    @tag skip: "CMS plugin fixtures not found at #{@plugins_dir}"
    test "CMS plugin fixtures", do: :ok
  end
end

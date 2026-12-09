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
    fuzzy_date: "fuzzy-date-field",
    map_camera: "map-camera-field",
    scene_shot: "scene-shot-field",
    transcript: "transcript-field"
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

  # color-picker and rating-field ship no fixtures, so their rules are pinned here.
  describe "color_picker (plugins/color-picker/backend/field_plugin.ex)" do
    @hex %{"format" => "hex", "allow_alpha" => false}

    test "accepts #rrggbb and #rgb" do
      assert PluginShapes.validate(:color_picker, "#1c3554", @hex) == :ok
      assert PluginShapes.validate(:color_picker, "#B3261E", @hex) == :ok
      assert PluginShapes.validate(:color_picker, "#abc", @hex) == :ok
    end

    test "rejects alpha unless allowed, and anything that is not a hex string" do
      assert {:error, _} = PluginShapes.validate(:color_picker, "#1c3554cc", @hex)

      assert :ok =
               PluginShapes.validate(:color_picker, "#1c3554cc", %{@hex | "allow_alpha" => true})

      assert {:error, _} = PluginShapes.validate(:color_picker, "1c3554", @hex)
      assert {:error, _} = PluginShapes.validate(:color_picker, "red", @hex)
      assert {:error, _} = PluginShapes.validate(:color_picker, 0x1C3554, @hex)
    end
  end

  describe "rating_field (plugins/rating-field/backend/field_plugin.ex)" do
    test "accepts integers from 0 to max_rating" do
      for n <- 0..5, do: assert(PluginShapes.validate(:rating, n, %{"max_rating" => 5}) == :ok)
      assert PluginShapes.validate(:rating, 7, %{}) |> elem(0) == :error
    end

    test "rejects negatives, values over the maximum and non-integers" do
      assert {:error, _} = PluginShapes.validate(:rating, -1, %{"max_rating" => 5})
      assert {:error, _} = PluginShapes.validate(:rating, 6, %{"max_rating" => 5})
      assert {:error, _} = PluginShapes.validate(:rating, 2.5, %{"max_rating" => 5})
      assert {:error, _} = PluginShapes.validate(:rating, "3", %{"max_rating" => 5})
    end
  end
end

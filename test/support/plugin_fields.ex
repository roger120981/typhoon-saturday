defmodule TyphoonSaturday.PluginFields do
  @moduledoc """
  Checks the plugin values of CMS entries against `TyphoonSaturday.PluginShapes`
  with the field configs of `TyphoonSaturday.CMS.Model`.
  """

  alias TyphoonSaturday.CMS.Model
  alias TyphoonSaturday.PluginShapes

  @shapes %{
    "color_picker" => :color_picker,
    "rating_field" => :rating,
    "fuzzy-date-field" => :fuzzy_date,
    "geojson-field" => :geojson,
    "lap-trace-field" => :lap_trace,
    "map-camera-field" => :map_camera,
    "scene-shot-field" => :scene_shot,
    "storm-track-field" => :storm_track,
    "time-series-field" => :time_series,
    "transcript-field" => :transcript
  }

  @doc "The PluginShapes rule name of each plugin field type."
  def shapes, do: @shapes

  @doc "Validates every plugin value in `data` of an entry of `type`; returns the errors."
  def errors(type, data) do
    for field <- Model.fields(type),
        shape = @shapes[field.type],
        shape != nil,
        Map.has_key?(data, field.name),
        {:error, message} <- [PluginShapes.validate(shape, data[field.name], field.config)] do
      "#{type}.#{field.name}: #{message}"
    end
  end
end

defmodule TyphoonSaturday.Camera do
  @moduledoc """
  Turns a chapter's map camera, as the CMS stores it (see
  `t:TyphoonSaturday.Content.camera/0`), into a holo_map camera call.

  It is pure, so the story page's action runs it in the browser and the tests
  run it on the server. A reader who prefers reduced motion gets a jump
  instead of an animated move, whatever the chapter asks for.
  """

  alias TyphoonSaturday.Content

  @type call :: {:fly_to | :ease_to | :jump_to, keyword()}

  @type view :: %{
          center: {number(), number()},
          zoom: number(),
          pitch: number(),
          bearing: number()
        }

  @doc """
  Returns the `HoloMap.API` function to call and its options.
  """
  @spec move(Content.camera(), boolean()) :: call()
  def move(camera, reduced_motion?)

  def move(%{"mode" => "fly"} = camera, false), do: {:fly_to, animated(camera)}
  def move(%{"mode" => "ease"} = camera, false), do: {:ease_to, animated(camera)}
  def move(camera, _reduced_motion?), do: {:jump_to, position(camera)}

  @doc """
  Returns the position a map starts at, for `HoloMap.Map`'s props.
  """
  @spec view(Content.camera()) :: view()
  def view(camera) do
    [center: center, zoom: zoom, pitch: pitch, bearing: bearing] = position(camera)

    %{center: center, zoom: zoom, pitch: pitch, bearing: bearing}
  end

  defp animated(%{"duration_ms" => duration} = camera) do
    position(camera) ++ [duration: duration]
  end

  defp position(%{"center" => [lng, lat], "zoom" => zoom, "pitch" => pitch, "bearing" => bearing}) do
    [center: {lng, lat}, zoom: zoom, pitch: pitch, bearing: bearing]
  end
end

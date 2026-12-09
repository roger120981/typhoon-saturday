defmodule TyphoonSaturday.Camera do
  @moduledoc """
  Turns a camera, as the CMS stores it (see `t:TyphoonSaturday.Content.camera/0`),
  into the position a holo_map map starts at.

  The chart's camera moves in the browser (`assets/js/chart/director.js`,
  with `camera.js` turning each camera into a MapLibre call), so a move
  inside a chapter and a move to the next chapter never race each other.
  """

  alias TyphoonSaturday.Content

  @type view :: %{
          center: {number(), number()},
          zoom: number(),
          pitch: number(),
          bearing: number()
        }

  @doc """
  Returns the position a map starts at, for `HoloMap.Map`'s props.
  """
  @spec view(Content.camera()) :: view()
  def view(camera) do
    [center: center, zoom: zoom, pitch: pitch, bearing: bearing] = position(camera)

    %{center: center, zoom: zoom, pitch: pitch, bearing: bearing}
  end

  defp position(%{"center" => [lng, lat], "zoom" => zoom, "pitch" => pitch, "bearing" => bearing}) do
    [center: {lng, lat}, zoom: zoom, pitch: pitch, bearing: bearing]
  end
end

defmodule TyphoonSaturday.Camera do
  @moduledoc """
  Turns a chapter's map camera, as the CMS stores it (see
  `t:TyphoonSaturday.Content.camera/0`), into what holo_map takes.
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

defmodule TyphoonSaturday.CameraTest do
  use ExUnit.Case, async: true

  alias TyphoonSaturday.Camera

  @suzuka %{
    "center" => [136.5327, 34.8437],
    "zoom" => 13.5,
    "pitch" => 45,
    "bearing" => -20,
    "duration_ms" => 2500,
    "mode" => "fly"
  }

  @position [center: {136.5327, 34.8437}, zoom: 13.5, pitch: 45, bearing: -20]

  describe "view/1" do
    test "gives the position the map starts at" do
      assert Camera.view(@suzuka) == %{
               center: {136.5327, 34.8437},
               zoom: 13.5,
               pitch: 45,
               bearing: -20
             }
    end
  end
end

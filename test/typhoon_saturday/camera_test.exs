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

  describe "move/2" do
    test "flies to the camera over its duration" do
      assert Camera.move(@suzuka, false) == {:fly_to, @position ++ [duration: 2500]}
    end

    test "eases to the camera over its duration" do
      camera = %{@suzuka | "mode" => "ease"}

      assert Camera.move(camera, false) == {:ease_to, @position ++ [duration: 2500]}
    end

    test "jumps to the camera without a duration" do
      camera = %{@suzuka | "mode" => "jump"}

      assert Camera.move(camera, false) == {:jump_to, @position}
    end

    test "jumps instead of flying or easing when the reader prefers reduced motion" do
      assert Camera.move(@suzuka, true) == {:jump_to, @position}
      assert Camera.move(%{@suzuka | "mode" => "ease"}, true) == {:jump_to, @position}
    end

    test "jumps when the mode is not one it knows" do
      camera = %{@suzuka | "mode" => "teleport"}

      assert Camera.move(camera, false) == {:jump_to, @position}
    end
  end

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

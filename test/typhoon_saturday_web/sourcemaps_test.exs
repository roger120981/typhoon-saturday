defmodule TyphoonSaturdayWeb.SourcemapsTest do
  use TyphoonSaturdayWeb.ConnCase, async: true

  # Hologram writes a sourcemap beside every bundle and its router serves them;
  # they are kept out of production, where :serve_sourcemaps is not set.
  test "does not serve the bundles' sourcemaps", %{conn: conn} do
    [sourcemap | _] =
      :hologram
      |> Application.app_dir("priv/static/runtime-*.js.map")
      |> Path.wildcard()

    conn = get(conn, "/hologram/" <> Path.basename(sourcemap))

    assert response(conn, 404) == ""
  end

  test "still serves the bundles", %{conn: conn} do
    [bundle | _] =
      :hologram
      |> Application.app_dir("priv/static/runtime-*.js")
      |> Path.wildcard()

    conn = get(conn, "/hologram/" <> Path.basename(bundle))

    assert response(conn, 200)
  end
end

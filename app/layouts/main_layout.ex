defmodule TyphoonSaturdayWeb.MainLayout do
  @moduledoc """
  The document around the story page: MapLibre's stylesheet, the app's own
  stylesheet and script, and Hologram's runtime.

  The app's script is a classic deferred script rather than a `js_import`:
  Hologram builds one bundle per page and would run an imported module again
  for each of them.
  """

  use Hologram.Component

  alias Hologram.UI.Runtime
  alias TyphoonSaturdayWeb.Endpoint

  prop :page_title, :string, default: "The Weekend the Typhoon Took Saturday"

  # Runs on the server only, so the digested asset paths of a release are
  # resolved here and the browser receives them as plain strings.
  def init(_props, component, _server) do
    put_state(component,
      maplibre_css: Endpoint.static_path("/assets/maplibre-gl.css"),
      app_css: Endpoint.static_path("/assets/css/app.css"),
      app_js: Endpoint.static_path("/assets/js/app.js")
    )
  end

  def template do
    ~HOLO"""
    <!DOCTYPE html>
    <html lang="en">
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1" />
        <title>{@page_title}</title>
        <link rel="stylesheet" href={@maplibre_css} />
        <link rel="stylesheet" href={@app_css} />
        <Runtime />
        <script defer src={@app_js}></script>
      </head>
      <body>
        <slot />
      </body>
    </html>
    """
  end
end

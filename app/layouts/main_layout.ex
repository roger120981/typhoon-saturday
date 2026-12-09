defmodule TyphoonSaturdayWeb.MainLayout do
  @moduledoc """
  The document around the story page: the two typefaces, MapLibre's
  stylesheet, the app's own stylesheet and scripts, and Hologram's runtime.

  The faces are preloaded at the same URLs the stylesheet and the map's
  style ask for, so each file is fetched once: in a release `phx.digest`
  rewrites the stylesheet's font URLs to their digested names, and the
  preloads and `TyphoonSaturdayWeb.ChartStyle` take theirs from the same
  manifest. (Preloading the undigested paths left both preloads unused.)

  `boot.js` is a small blocking script: it marks the document as scripted
  and picks the reader's units before the first paint, so figures never
  switch under the reader's eyes. The app's script is a classic deferred
  script rather than a `js_import`: Hologram builds one bundle per page and
  would run an imported module again for each of them.

  The visit counter's script (`TyphoonSaturdayWeb.VisitCounter`) is loaded
  only when the deployment configures one.
  """

  use Hologram.Component

  alias Hologram.UI.Runtime
  alias TyphoonSaturdayWeb.Endpoint
  alias TyphoonSaturdayWeb.VisitCounter

  prop :page_title, :string, default: "The Weekend the Typhoon Took Saturday"

  prop :description, :string,
    default:
      "Typhoon Hagibis, the 2019 Japanese Grand Prix at Suzuka, and the day of the race weekend that never happened."

  state :maplibre_css, :string
  state :app_css, :string
  state :app_js, :string
  state :boot_js, :string
  state :gothic_font, :string
  state :literata_font, :string
  # The visit counter's script, `nil` unless the deployment configures one.
  state :counter, :any

  # Runs on the server only, so the digested asset paths of a release are
  # resolved here and the browser receives them as plain strings.
  def init(_props, component, _server) do
    put_state(component,
      maplibre_css: Endpoint.static_path("/assets/maplibre-gl.css"),
      app_css: Endpoint.static_path("/assets/css/app.css"),
      app_js: Endpoint.static_path("/assets/js/app.js"),
      boot_js: Endpoint.static_path("/assets/js/boot.js"),
      gothic_font: Endpoint.static_path("/fonts/routed-gothic.woff2"),
      literata_font: Endpoint.static_path("/fonts/literata.woff2"),
      counter: VisitCounter.script()
    )
  end

  def template do
    ~HOLO"""
    <!DOCTYPE html>
    <html lang="en">
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1" />
        <meta name="description" content={@description} />
        <meta name="color-scheme" content="light" />
        <meta name="theme-color" content="#e8edee" />
        <title>{@page_title}</title>
        <link rel="preload" href={@gothic_font} as="font" type="font/woff2" crossorigin="anonymous" />
        <link rel="preload" href={@literata_font} as="font" type="font/woff2" crossorigin="anonymous" />
        <link rel="stylesheet" href={@maplibre_css} />
        <link rel="stylesheet" href={@app_css} />
        <script src={@boot_js}></script>
        <Runtime />
        <script defer src={@app_js}></script>
        {%if @counter}
          <script defer src={@counter.src} data-website-id={@counter.website_id}></script>
        {/if}
      </head>
      <body>
        <slot />
      </body>
    </html>
    """
  end
end

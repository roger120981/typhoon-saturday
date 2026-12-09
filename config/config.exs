# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :typhoon_saturday,
  generators: [timestamp_type: :utc_datetime]

# Configure the endpoint
config :typhoon_saturday, TyphoonSaturdayWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: TyphoonSaturdayWeb.ErrorHTML, json: TyphoonSaturdayWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: TyphoonSaturday.PubSub

# Where the story's content comes from: the snapshot bundled in
# priv/cms/snapshot.json. config/runtime.exs switches to the CMS when CMS_URL
# is set; see TyphoonSaturday.Content.
config :typhoon_saturday, TyphoonSaturday.Content, adapter: TyphoonSaturday.Content.Snapshot

# Configure esbuild (the version is required). It builds the app's own script
# and stylesheet; Hologram bundles the pages, holo_map and MapLibre itself.
config :esbuild,
  version: "0.25.4",
  typhoon_saturday: [
    args:
      ~w(js/boot.js js/app.js css/app.css --bundle --target=es2022 --outdir=../priv/static/assets --external:/fonts/*),
    cd: Path.expand("../assets", __DIR__)
  ]

# `mix phx.digest` also compresses MapLibre's worker, an .mjs module.
config :phoenix,
  gzippable_exts: ~w(.js .mjs .map .css .txt .text .html .json .svg .eot .ttf)

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"

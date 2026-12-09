import Config

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# Hologram's own settings are compile-time, so they live in config.exs.

# A release only starts the web server when PHX_SERVER is set, which the
# release's `bin/server` script does.
if System.get_env("PHX_SERVER") do
  config :typhoon_saturday, TyphoonSaturdayWeb.Endpoint, server: true
end

# The story's content. With CMS_URL set the app reads the headless CMS with a
# read-only key, server-side, and caches it (TyphoonSaturday.Content.CMS);
# without it, it serves the bundled snapshot. Tests always use the snapshot.
if config_env() != :test do
  case System.get_env("CMS_URL", "") do
    "" ->
      :ok

    cms_url ->
      case {System.get_env("CMS_READ_KEY", ""), config_env()} do
        {"", :prod} ->
          raise "environment variable CMS_READ_KEY is missing; CMS_URL is set"

        {"", _env} ->
          # Outside production CMS_URL alone is enough for `mix cms.load`,
          # which writes with CMS_WRITE_KEY; the app keeps the snapshot.
          :ok

        {read_key, _env} ->
          config :typhoon_saturday, TyphoonSaturday.Content, adapter: TyphoonSaturday.Content.CMS

          config :typhoon_saturday, TyphoonSaturday.Content.CMS,
            url: cms_url,
            read_key: read_key,
            ttl_seconds: String.to_integer(System.get_env("CMS_CACHE_TTL_SECONDS", "300"))
      end
  end

  # The visit counter (TyphoonSaturdayWeb.VisitCounter): Umami's script URL and
  # the site's ID. With both set the page loads the script; otherwise nothing.
  case {System.get_env("UMAMI_SCRIPT_URL", ""), System.get_env("UMAMI_WEBSITE_ID", "")} do
    {"", _id} -> :ok
    {_url, ""} -> :ok
    {url, id} -> config :typhoon_saturday, :visit_counter, script_url: url, website_id: id
  end

  # The secret of the CMS's webhook to POST /cms/refresh; unset, the route is off.
  case System.get_env("CMS_WEBHOOK_SECRET", "") do
    "" -> :ok
    secret -> config :typhoon_saturday, TyphoonSaturdayWeb.Plugs.CmsWebhook, secret: secret
  end
end

if config_env() == :dev do
  config :typhoon_saturday, TyphoonSaturdayWeb.Endpoint,
    http: [port: String.to_integer(System.get_env("PORT", "4000"))]
end

if config_env() == :prod do
  # Signs and encrypts cookies, and Hologram's own tokens; Hologram also reads
  # it from the environment directly. Generate one with `mix phx.gen.secret`.
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  # The public host name. The app is served over HTTPS by a reverse proxy
  # that terminates TLS, so generated URLs use https and port 443.
  host =
    System.get_env("PHX_HOST") ||
      raise "environment variable PHX_HOST is missing, e.g. PHX_HOST=story.example.org"

  port = String.to_integer(System.get_env("PORT", "3000"))

  config :typhoon_saturday, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")

  config :typhoon_saturday, TyphoonSaturdayWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    http: [
      # Listen on all interfaces, IPv6 and IPv4 alike. IPv4 peers then show up
      # as IPv4-mapped IPv6 addresses, see TyphoonSaturdayWeb.Plugs.ForwardedHeaders.
      ip: {0, 0, 0, 0, 0, 0, 0, 0},
      port: port
    ],
    secret_key_base: secret_key_base
end

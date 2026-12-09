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

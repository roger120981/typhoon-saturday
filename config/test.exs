import Config

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :typhoon_saturday, TyphoonSaturdayWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "YUrtmU6nIHelRBQmLThzjDFYFTsxkZANS4iDSYJAkl0up8TEeIgNnmYHFkvkIzNp",
  server: false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true

# Lets tests deliver signed CMS webhooks through the endpoint.
config :typhoon_saturday, TyphoonSaturdayWeb.Plugs.CmsWebhook,
  secret: "test-webhook-secret-0123456789abcdef"

defmodule TyphoonSaturday.MixProject do
  use Mix.Project

  def project do
    [
      app: :typhoon_saturday,
      version: "0.1.0",
      elixir: "~> 1.19",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      aliases: aliases(),
      deps: deps(),
      compilers: Mix.compilers() ++ [:hologram],
      listeners: [Phoenix.CodeReloader],
      releases: [typhoon_saturday: [include_executables_for: [:unix]]]
    ]
  end

  # Configuration for the OTP application.
  #
  # Type `mix help compile.app` for more information.
  def application do
    [
      mod: {TyphoonSaturday.Application, []},
      extra_applications: [:logger, :runtime_tools]
    ]
  end

  def cli do
    [
      preferred_envs: [precommit: :test]
    ]
  end

  # Hologram pages, layouts and components live in `app/`.
  defp elixirc_paths(:test), do: ["app", "lib", "test/support"]
  defp elixirc_paths(_), do: ["app", "lib"]

  # Specifies your project dependencies.
  #
  # Type `mix help deps` for examples and options.
  defp deps do
    [
      {:phoenix, "~> 1.8.15"},
      {:phoenix_html, "~> 4.1"},
      {:hologram, "~> 0.12.11"},
      {:holo_map, "~> 0.4"},
      {:esbuild, "~> 0.10", runtime: Mix.env() == :dev},
      {:telemetry_metrics, "~> 1.0"},
      {:telemetry_poller, "~> 1.0"},
      {:jason, "~> 1.2"},
      {:dns_cluster, "~> 0.2.0"},
      {:bandit, "~> 1.5"},
      {:req, "~> 0.5"}
    ]
  end

  # Aliases are shortcuts or tasks specific to the current project.
  # For example, to install project dependencies and perform other setup tasks, run:
  #
  #     $ mix setup
  #
  # See the documentation for `Mix` for more info on aliases.
  #
  # MapLibre is installed from npm before compiling: Hologram resolves the
  # `maplibre-gl` import of holo_map against `assets/package.json` when it
  # builds the page bundle.
  defp aliases do
    [
      setup: ["deps.get", "assets.setup", "assets.build"],
      "assets.setup": ["esbuild.install --if-missing", "assets.npm"],
      "assets.npm": &install_npm_packages/1,
      "assets.maplibre": &copy_maplibre_files/1,
      "assets.build": ["compile", "esbuild typhoon_saturday", "assets.maplibre"],
      "assets.deploy": [
        "esbuild typhoon_saturday --minify",
        "assets.maplibre",
        "phx.digest"
      ],
      "test.js": &run_js_tests/1,
      precommit: [
        "compile --warnings-as-errors",
        "deps.unlock --unused",
        "format",
        "test",
        "test.js"
      ]
    ]
  end

  # The browser modules' tests run on Node's own test runner, with no npm
  # package: `mix test.js` (or `npm test --prefix assets`).
  defp run_js_tests(_args) do
    files = Path.wildcard("assets/js/test/*.test.js")
    {_output, status} = System.cmd("node", ["--test" | files], into: IO.stream())

    if status != 0, do: Mix.raise("the JavaScript tests failed")
  end

  defp install_npm_packages(_args) do
    {_output, 0} =
      System.cmd("npm", ["ci", "--prefix", "assets", "--no-audit", "--no-fund"],
        into: IO.stream()
      )
  end

  # MapLibre starts its tile worker from a URL and needs its own stylesheet, so
  # both are served as static files next to the app's assets.
  defp copy_maplibre_files(_args) do
    dist = "assets/node_modules/maplibre-gl/dist"
    File.mkdir_p!("priv/static/assets")

    for file <- ~w(maplibre-gl.css maplibre-gl-worker.mjs) do
      File.cp!(Path.join(dist, file), Path.join("priv/static/assets", file))
    end
  end
end

defmodule TyphoonSaturday.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      TyphoonSaturdayWeb.Telemetry,
      {DNSCluster, query: Application.get_env(:typhoon_saturday, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: TyphoonSaturday.PubSub},
      # Start a worker by calling: TyphoonSaturday.Worker.start_link(arg)
      # {TyphoonSaturday.Worker, arg},
      # Start to serve requests, typically the last entry
      TyphoonSaturdayWeb.Endpoint
    ]

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: TyphoonSaturday.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    TyphoonSaturdayWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end

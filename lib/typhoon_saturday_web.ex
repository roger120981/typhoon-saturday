defmodule TyphoonSaturdayWeb do
  @moduledoc """
  The entrypoint for the Phoenix side of the web interface: the router and
  controllers.

  The story itself is rendered by Hologram: its layout and page live in `app/`.

  This can be used in your application as:

      use TyphoonSaturdayWeb, :controller
      use TyphoonSaturdayWeb, :router

  Do NOT define functions inside the quoted expressions below. Instead,
  define additional modules and import those modules here.
  """

  def static_paths, do: ~w(assets audio fonts favicon.ico robots.txt)

  def router do
    quote do
      use Phoenix.Router, helpers: false

      import Plug.Conn
      import Phoenix.Controller
    end
  end

  def controller do
    quote do
      use Phoenix.Controller, formats: [:html, :json]

      import Plug.Conn
    end
  end

  @doc """
  When used, dispatch to the appropriate controller/router/etc.
  """
  defmacro __using__(which) when is_atom(which) do
    apply(__MODULE__, which, [])
  end
end

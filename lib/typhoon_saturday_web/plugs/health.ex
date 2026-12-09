defmodule TyphoonSaturdayWeb.Plugs.Health do
  @moduledoc """
  Answers `GET /healthz` with `{"status":"ok"}`.

  It is the first plug in the endpoint, ahead of the session, request logging
  and both routers, so a health check costs next to nothing and leaves no
  cookie and no log line behind.
  """

  @behaviour Plug

  import Plug.Conn

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(%Plug.Conn{method: method, path_info: ["healthz"]} = conn, _opts)
      when method in ["GET", "HEAD"] do
    conn
    |> put_resp_content_type("application/json")
    |> send_resp(200, ~s({"status":"ok"}))
    |> halt()
  end

  def call(conn, _opts), do: conn
end

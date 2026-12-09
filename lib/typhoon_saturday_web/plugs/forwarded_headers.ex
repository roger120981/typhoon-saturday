defmodule TyphoonSaturdayWeb.Plugs.ForwardedHeaders do
  @moduledoc """
  Applies the `x-forwarded-*` headers of the reverse proxy that terminates TLS
  in front of the app, and only of it.

  The app is reachable only on a private network shared with the proxy, so a
  request is trusted when its peer is a loopback or private address. A
  dual-stack listener reports an IPv4 peer as an IPv4-mapped IPv6 address
  (`::ffff:172.18.0.3`), which is unwrapped before the check.

  Scheme, host and port come through `Plug.RewriteOn`. The client address is
  the last `x-forwarded-for` entry, the one the proxy appended itself: the
  entries before it are whatever the client sent.
  """

  @behaviour Plug

  import Bitwise
  import Plug.Conn, only: [get_req_header: 2]

  @rewrite_on Plug.RewriteOn.init([:x_forwarded_proto, :x_forwarded_host, :x_forwarded_port])

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(conn, _opts) do
    if trusted_proxy?(conn.remote_ip) do
      conn
      |> Plug.RewriteOn.call(@rewrite_on)
      |> put_client_ip()
    else
      conn
    end
  end

  defp put_client_ip(conn) do
    with [_ | _] = values <- get_req_header(conn, "x-forwarded-for"),
         entry = values |> List.last() |> String.split(",") |> List.last() |> String.trim(),
         {:ok, client_ip} <- :inet.parse_address(String.to_charlist(entry)) do
      %{conn | remote_ip: client_ip}
    else
      _ -> conn
    end
  end

  defp trusted_proxy?({0, 0, 0, 0, 0, 0xFFFF, high, low}),
    do: trusted_proxy?({high >>> 8, high &&& 0xFF, low >>> 8, low &&& 0xFF})

  defp trusted_proxy?({127, _, _, _}), do: true
  defp trusted_proxy?({10, _, _, _}), do: true
  defp trusted_proxy?({172, second, _, _}) when second in 16..31, do: true
  defp trusted_proxy?({192, 168, _, _}), do: true
  defp trusted_proxy?({0, 0, 0, 0, 0, 0, 0, 1}), do: true
  defp trusted_proxy?({first, _, _, _, _, _, _, _}) when (first &&& 0xFE00) == 0xFC00, do: true
  defp trusted_proxy?(_ip), do: false
end

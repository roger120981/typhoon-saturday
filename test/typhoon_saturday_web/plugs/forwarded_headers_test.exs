defmodule TyphoonSaturdayWeb.Plugs.ForwardedHeadersTest do
  use ExUnit.Case, async: true

  import Plug.Conn
  import Plug.Test

  alias TyphoonSaturdayWeb.Plugs.ForwardedHeaders

  defp forwarded_request(peer) do
    conn(:get, "/")
    |> Map.put(:remote_ip, peer)
    |> put_req_header("x-forwarded-proto", "https")
    |> put_req_header("x-forwarded-host", "story.example.org")
    |> put_req_header("x-forwarded-port", "443")
    |> put_req_header("x-forwarded-for", "198.51.100.9, 203.0.113.7")
    |> ForwardedHeaders.call(ForwardedHeaders.init([]))
  end

  test "applies the forwarded headers of a proxy on a private network" do
    conn = forwarded_request({172, 18, 0, 3})

    assert conn.scheme == :https
    assert conn.host == "story.example.org"
    assert conn.port == 443
  end

  test "takes the client address the proxy appended, the last one" do
    conn = forwarded_request({10, 0, 0, 2})

    assert conn.remote_ip == {203, 0, 113, 7}
  end

  test "trusts a private proxy seen as an IPv4-mapped IPv6 address" do
    # ::ffff:172.18.0.3, as a dual-stack listener reports an IPv4 peer
    conn = forwarded_request({0, 0, 0, 0, 0, 0xFFFF, 0xAC12, 0x0003})

    assert conn.scheme == :https
    assert conn.remote_ip == {203, 0, 113, 7}
  end

  test "ignores forwarded headers from a public address" do
    conn = forwarded_request({198, 51, 100, 4})

    assert conn.scheme == :http
    assert conn.host == "www.example.com"
    assert conn.remote_ip == {198, 51, 100, 4}
  end

  test "leaves a request without forwarded headers alone" do
    conn = ForwardedHeaders.call(conn(:get, "/"), ForwardedHeaders.init([]))

    assert conn.scheme == :http
    assert conn.remote_ip == {127, 0, 0, 1}
  end
end

defmodule TyphoonSaturdayWeb.Plugs.CmsWebhookTest do
  use ExUnit.Case, async: true

  import Plug.Conn
  import Plug.Test

  alias TyphoonSaturdayWeb.Plugs.CmsWebhook

  @secret "test-webhook-secret-0123456789abcdef"
  @now 1_760_000_000
  @body ~s({"event":"entry.published","data":{"id":"1"}})

  defp opts(extra \\ []) do
    test = self()

    CmsWebhook.init(
      Keyword.merge(
        [
          secret: @secret,
          now_s: fn -> @now end,
          refresh: fn -> send(test, :refreshed) && :ok end
        ],
        extra
      )
    )
  end

  defp sign(body, timestamp, secret \\ @secret) do
    "sha256=" <>
      Base.encode16(:crypto.mac(:hmac, :sha256, secret, "#{timestamp}.#{body}"), case: :lower)
  end

  defp delivery(body \\ @body, headers) do
    Enum.reduce(headers, conn(:post, "/cms/refresh", body), fn {k, v}, conn ->
      put_req_header(conn, k, v)
    end)
  end

  defp signed(prefix \\ "x-cms", timestamp \\ @now, body \\ @body) do
    delivery(body, [
      {"#{prefix}-timestamp", Integer.to_string(timestamp)},
      {"#{prefix}-signature", sign(body, timestamp)},
      {"content-type", "application/json"}
    ])
  end

  test "a signed delivery schedules a refresh" do
    conn = CmsWebhook.call(signed(), opts())

    assert conn.halted
    assert conn.status == 202
    assert_received :refreshed
  end

  test "accepts the header prefix of a branded CMS" do
    conn = CmsWebhook.call(signed("x-apexcms"), opts())

    assert conn.status == 202
    assert_received :refreshed
  end

  test "refuses a wrong signature, a stale or future timestamp, or none at all" do
    wrong =
      delivery([
        {"x-cms-timestamp", "#{@now}"},
        {"x-cms-signature", sign(@body, @now, "another-secret")}
      ])

    tampered =
      delivery(~s({"event":"entry.deleted"}), [
        {"x-cms-timestamp", "#{@now}"},
        {"x-cms-signature", sign(@body, @now)}
      ])

    for conn <- [
          wrong,
          tampered,
          signed("x-cms", @now - 301),
          signed("x-cms", @now + 301),
          delivery([])
        ] do
      conn = CmsWebhook.call(conn, opts())
      assert conn.status == 401
    end

    refute_received :refreshed
  end

  test "is switched off without a secret" do
    conn = CmsWebhook.call(signed(), opts(secret: nil))

    assert conn.status == 404
    refute_received :refreshed
  end

  test "refuses an oversized body" do
    body = String.duplicate("x", 300)
    conn = CmsWebhook.call(signed("x-cms", @now, body), opts(max_body_bytes: 100))

    assert conn.status == 413
    refute_received :refreshed
  end

  test "leaves every other request alone" do
    for conn <- [conn(:get, "/cms/refresh"), conn(:post, "/cms/other", "")] do
      conn = CmsWebhook.call(conn, opts())
      refute conn.halted
      assert conn.status == nil
    end
  end

  test "is wired into the endpoint ahead of the body parsers" do
    # config/test.exs sets this secret for the endpoint.
    conn =
      signed("x-cms", System.os_time(:second))
      |> TyphoonSaturdayWeb.Endpoint.call([])

    assert conn.status == 202
    assert Jason.decode!(conn.resp_body) == %{"status" => "accepted"}
  end
end

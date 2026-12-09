defmodule TyphoonSaturdayWeb.Plugs.CmsWebhook do
  @moduledoc """
  Receives the CMS's webhook at `POST /cms/refresh` and asks the content to
  refresh (`TyphoonSaturday.Content.refresh/0`).

  The CMS signs each delivery: `<prefix>-Timestamp` is the Unix time it was
  signed and `<prefix>-Signature` is `sha256=` and the hex HMAC-SHA256 of
  `"<timestamp>.<raw body>"` with the webhook's secret. The prefix is
  `X-CMS` unless the CMS is branded (`X-ApexCMS`, for one), so any prefix is
  accepted. A delivery is accepted only with a valid signature and a
  timestamp within five minutes; its body is not used otherwise.

  It sits before `Plug.Parsers`, since the signature covers the raw body.
  Without a secret (`CMS_WEBHOOK_SECRET`) the route does not exist (404).

  Answers: `202` accepted, `401` bad or missing signature, `413` body over
  `:max_body_bytes` (2 MB).
  """

  @behaviour Plug

  import Plug.Conn

  @tolerance_s 300
  @max_body_bytes 2_000_000

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(%Plug.Conn{method: "POST", path_info: ["cms", "refresh"]} = conn, opts) do
    secret = Keyword.get_lazy(opts, :secret, &configured_secret/0)

    cond do
      secret in [nil, ""] ->
        reply(conn, 404, "not found")

      true ->
        case read_whole_body(conn, Keyword.get(opts, :max_body_bytes, @max_body_bytes)) do
          {:ok, body, conn} ->
            now = Keyword.get(opts, :now_s, &system_now_s/0).()

            if valid?(conn, body, secret, now) do
              Keyword.get(opts, :refresh, &TyphoonSaturday.Content.refresh/0).()
              reply(conn, 202, "accepted", :status)
            else
              reply(conn, 401, "invalid signature")
            end

          {:too_large, conn} ->
            reply(conn, 413, "body too large")
        end
    end
  end

  def call(conn, _opts), do: conn

  defp valid?(conn, body, secret, now) do
    with {:ok, timestamp} <- header_with_suffix(conn, "-timestamp"),
         {:ok, signature} <- header_with_suffix(conn, "-signature"),
         {signed_at, ""} <- Integer.parse(timestamp),
         true <- abs(now - signed_at) <= @tolerance_s do
      expected = "sha256=" <> hex_hmac(secret, timestamp <> "." <> body)
      Plug.Crypto.secure_compare(expected, signature)
    else
      _ -> false
    end
  end

  defp header_with_suffix(conn, suffix) do
    case for({name, value} <- conn.req_headers, String.ends_with?(name, suffix), do: value) do
      [value] -> {:ok, value}
      _ -> :error
    end
  end

  defp hex_hmac(secret, payload),
    do: :crypto.mac(:hmac, :sha256, secret, payload) |> Base.encode16(case: :lower)

  defp read_whole_body(conn, max, acc \\ []) do
    case read_body(conn, length: max) do
      {:ok, chunk, conn} -> within(conn, [acc | chunk], max, :ok)
      {:more, chunk, conn} -> within(conn, [acc | chunk], max, :more)
      {:error, _reason} -> {:too_large, conn}
    end
  end

  defp within(conn, acc, max, status) do
    cond do
      IO.iodata_length(acc) > max -> {:too_large, conn}
      status == :more -> read_whole_body(conn, max, acc)
      true -> {:ok, IO.iodata_to_binary(acc), conn}
    end
  end

  defp reply(conn, status, message, key \\ :error) do
    conn
    |> put_resp_content_type("application/json")
    |> send_resp(status, Jason.encode!(%{key => message}))
    |> halt()
  end

  defp configured_secret do
    :typhoon_saturday |> Application.get_env(__MODULE__, []) |> Keyword.get(:secret)
  end

  defp system_now_s, do: System.os_time(:second)
end

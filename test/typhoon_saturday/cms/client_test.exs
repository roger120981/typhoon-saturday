defmodule TyphoonSaturday.CMS.ClientTest do
  use ExUnit.Case, async: true

  alias TyphoonSaturday.CMS.Client

  @key "cms_secret_key_value"

  setup do
    test = self()

    client =
      Client.new("https://cms.test/", @key,
        req_options: [plug: {Req.Test, __MODULE__}],
        sleep: fn ms -> send(test, {:slept, ms}) end,
        now_s: fn -> 1_000 end
      )

    %{client: client}
  end

  test "sends the key as a bearer token to the API's v1 paths", %{client: client} do
    Req.Test.expect(__MODULE__, fn conn ->
      assert conn.request_path == "/api/v1/content-types"
      assert Plug.Conn.get_req_header(conn, "authorization") == ["Bearer " <> @key]
      Req.Test.json(conn, %{"data" => []})
    end)

    assert {:ok, %{"data" => []}} = Client.get(client, "/content-types")
  end

  test "posts JSON bodies", %{client: client} do
    Req.Test.expect(__MODULE__, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      assert conn.method == "POST"
      assert Jason.decode!(body) == %{"data" => %{"key" => "a"}}
      conn |> Plug.Conn.put_status(201) |> Req.Test.json(%{"data" => %{"id" => "1"}})
    end)

    assert {:ok, %{"data" => %{"id" => "1"}}} =
             Client.post(client, "/content-types/series/entries", %{"data" => %{"key" => "a"}})
  end

  test "waits as long as Retry-After says when rate limited, then retries", %{client: client} do
    Req.Test.expect(__MODULE__, fn conn ->
      conn
      |> Plug.Conn.put_resp_header("retry-after", "7")
      |> Plug.Conn.put_status(429)
      |> Req.Test.json(%{"error" => %{"message" => "Rate limit exceeded", "retry_after" => 7}})
    end)

    Req.Test.expect(__MODULE__, &Req.Test.json(&1, %{"data" => []}))

    assert {:ok, _} = Client.post(client, "/content-types", %{})
    assert_received {:slept, 7000}
  end

  test "gives up after a bounded number of rate-limited attempts", %{client: client} do
    client = %{client | max_retries: 2}

    Req.Test.expect(__MODULE__, 3, fn conn ->
      conn
      |> Plug.Conn.put_resp_header("retry-after", "1")
      |> Plug.Conn.put_status(429)
      |> Req.Test.json(%{})
    end)

    assert {:error, %{status: 429}} = Client.get(client, "/content-types")
    assert_received {:slept, 1000}
    assert_received {:slept, 1000}
    refute_received {:slept, _}
  end

  test "pauses until the window resets when no requests remain", %{client: client} do
    Req.Test.expect(__MODULE__, fn conn ->
      conn
      |> Plug.Conn.put_resp_header("x-ratelimit-remaining", "0")
      |> Plug.Conn.put_resp_header("x-ratelimit-reset", "1012")
      |> Req.Test.json(%{"data" => []})
    end)

    assert {:ok, _} = Client.get(client, "/content-types")
    assert_received {:slept, 12_000}
  end

  test "spaces requests by the configured interval", %{client: client} do
    client = %{client | interval_ms: 300}
    Req.Test.expect(__MODULE__, 2, &Req.Test.json(&1, %{"data" => []}))

    Client.get(client, "/content-types")
    Client.get(client, "/content-types")

    assert_received {:slept, 300}
    assert_received {:slept, 300}
  end

  test "retries reads after a server error, never writes", %{client: client} do
    Req.Test.expect(__MODULE__, fn conn -> Plug.Conn.send_resp(conn, 503, "") end)
    Req.Test.expect(__MODULE__, &Req.Test.json(&1, %{"data" => []}))
    assert {:ok, _} = Client.get(client, "/content-types")
    assert_received {:slept, 1000}

    Req.Test.expect(__MODULE__, fn conn -> Plug.Conn.send_resp(conn, 503, "") end)
    assert {:error, %{status: 503}} = Client.post(client, "/content-types", %{})
    refute_received {:slept, _}
  end

  test "reports the CMS's error message, never the key", %{client: client} do
    Req.Test.expect(__MODULE__, fn conn ->
      conn
      |> Plug.Conn.put_status(403)
      |> Req.Test.json(%{
        "error" => %{"message" => "Forbidden: this action requires the admin scope"}
      })
    end)

    assert {:error, error} = Client.post(client, "/content-types", %{})
    assert Exception.message(error) =~ "POST /content-types answered 403"
    assert Exception.message(error) =~ "admin scope"
    refute inspect(error) =~ @key
    refute inspect(client) =~ @key
  end

  test "lists every page of a collection", %{client: client} do
    Req.Test.expect(__MODULE__, 2, fn conn ->
      page = String.to_integer(conn.query_params["page"])
      assert conn.query_params["page_size"] == "100"
      Req.Test.json(conn, %{"data" => [%{"n" => page}], "meta" => %{"total_pages" => 2}})
    end)

    assert {:ok, [%{"n" => 1}, %{"n" => 2}]} =
             Client.list(client, "/content-types/series/entries", status: "draft")
  end

  test "requires an http(s) URL and a key" do
    assert_raise ArgumentError, fn -> Client.new("cms.test", @key) end
    assert_raise ArgumentError, fn -> Client.new("https://cms.test", "") end
  end
end

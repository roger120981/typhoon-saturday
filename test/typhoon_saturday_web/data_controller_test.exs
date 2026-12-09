defmodule TyphoonSaturdayWeb.DataControllerTest do
  use TyphoonSaturdayWeb.ConnCase, async: true

  alias TyphoonSaturday.Content.Snapshot

  test "serves a dataset as JSON with a strong ETag", %{conn: conn} do
    conn = get(conn, "/data/hakone_rain_10min.json")
    {:ok, dataset} = Snapshot.dataset("hakone_rain_10min")

    assert conn.status == 200
    assert conn.resp_body == dataset.body
    assert [content_type] = get_resp_header(conn, "content-type")
    assert content_type =~ "application/json"
    assert get_resp_header(conn, "etag") == [dataset.etag]
    assert get_resp_header(conn, "cache-control") == ["public, max-age=300"]
    assert get_resp_header(conn, "x-content-type-options") == ["nosniff"]
  end

  test "answers 304 when the client already has it", %{conn: conn} do
    {:ok, dataset} = Snapshot.dataset("timeline")

    for header <- [dataset.etag, "W/" <> dataset.etag, ~s("other", #{dataset.etag}), "*"] do
      conn =
        conn
        |> recycle()
        |> put_req_header("if-none-match", header)
        |> get("/data/timeline.json")

      assert conn.status == 304, header
      assert conn.resp_body == ""
      assert get_resp_header(conn, "etag") == [dataset.etag]
    end

    conn =
      conn
      |> recycle()
      |> put_req_header("if-none-match", ~s("stale"))
      |> get("/data/timeline.json")

    assert conn.status == 200
  end

  test "lists every dataset in index.json", %{conn: conn} do
    index = conn |> get("/data/index.json") |> json_response(200)

    keys = Enum.map(index["datasets"], & &1["key"])
    assert "suzuka_lap_trace" in keys
    assert "narration" in keys
  end

  test "answers 404 for anything else", %{conn: conn} do
    for path <- [
          "/data/missing.json",
          "/data/timeline",
          "/data/..%2Fmix.exs",
          "/data/TIMELINE.json"
        ] do
      assert conn |> recycle() |> get(path) |> json_response(404) == %{"error" => "not found"}
    end
  end
end

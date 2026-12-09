defmodule TyphoonSaturdayWeb.Plugs.HealthTest do
  use TyphoonSaturdayWeb.ConnCase, async: true

  test "GET /healthz answers 200 with a JSON status", %{conn: conn} do
    conn = get(conn, "/healthz")

    assert json_response(conn, 200) == %{"status" => "ok"}
  end

  test "GET /healthz sets no session cookie", %{conn: conn} do
    conn = get(conn, "/healthz")

    assert get_resp_header(conn, "set-cookie") == []
  end
end

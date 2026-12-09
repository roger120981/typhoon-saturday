defmodule TyphoonSaturdayWeb.DataController do
  @moduledoc """
  Serves the story's datasets as JSON at `/data/<key>.json`, `index.json`
  listing them all.

  Each answer carries a strong ETag, so a browser revalidates with
  `If-None-Match` and gets a `304` while the content has not changed. The
  content comes from `TyphoonSaturday.Content`, so it is the CMS's when the
  CMS adapter is configured, and never includes its key.
  """

  use TyphoonSaturdayWeb, :controller

  alias TyphoonSaturday.Content

  @file_name ~r/\A([a-z0-9]+(?:_[a-z0-9]+)*)\.json\z/
  @max_age 300

  def show(conn, %{"file" => file}) do
    with [_, key] <- Regex.run(@file_name, file),
         {:ok, dataset} <- Content.dataset(key) do
      conn =
        conn
        |> put_resp_header("etag", dataset.etag)
        |> put_resp_header("cache-control", "public, max-age=#{@max_age}")
        |> put_resp_header("x-content-type-options", "nosniff")

      if fresh?(conn, dataset.etag) do
        send_resp(conn, 304, "")
      else
        conn
        |> put_resp_content_type("application/json")
        |> send_resp(200, dataset.body)
      end
    else
      _ ->
        conn
        |> put_resp_header("x-content-type-options", "nosniff")
        |> put_status(404)
        |> json(%{error: "not found"})
    end
  end

  # If-None-Match uses the weak comparison (RFC 9110, 13.1.2).
  defp fresh?(conn, etag) do
    conn
    |> get_req_header("if-none-match")
    |> Enum.flat_map(&String.split(&1, ","))
    |> Enum.map(&String.trim/1)
    |> Enum.any?(fn tag -> tag == "*" or String.trim_leading(tag, "W/") == etag end)
  end
end

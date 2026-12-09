defmodule TyphoonSaturdayWeb.NarrationAudioTest do
  use TyphoonSaturdayWeb.ConnCase, async: true

  # The chapters' narration transcripts point at these paths (`media_url`).
  test "serves each chapter's narration recording as a static file", %{conn: conn} do
    for n <- 1..7 do
      path = "/audio/narration/0#{n}.mp3"
      conn = get(conn, path)

      assert conn.status == 200, "#{path} answered #{conn.status}"
      assert [content_type] = get_resp_header(conn, "content-type")
      assert content_type =~ "audio/mpeg"
      assert byte_size(conn.resp_body) < 1_000_000
    end
  end

  test "keeps each recording's cues next to the script", %{conn: _conn} do
    cues = "data/narration/cues.json" |> File.read!() |> Jason.decode!()

    assert cues |> Map.keys() |> Enum.sort() == Enum.map(1..7, &"0#{&1}.mp3")
    assert File.exists?("data/narration/script.md")
  end
end

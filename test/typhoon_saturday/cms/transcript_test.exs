defmodule TyphoonSaturday.CMS.TranscriptTest do
  use ExUnit.Case, async: true

  alias TyphoonSaturday.CMS.Transcript
  alias TyphoonSaturday.PluginShapes

  @cues %{
    "duration" => 12.5,
    "cues" => [
      %{"start" => 0.0, "end" => 4.2, "text" => "On Saturday the grandstands were empty."},
      %{"start" => 4.2, "end" => 12.5, "text" => "The reason for caution lay to the east."}
    ]
  }

  test "builds a transcript value with one narrator from sentence cues" do
    value = Transcript.from_cues(@cues, "/audio/narration/03.mp3")

    assert value["language"] == "en"
    assert value["media_url"] == "/audio/narration/03.mp3"
    assert value["speakers"] == [%{"id" => "narrator", "name" => "Narrator", "role" => nil}]

    assert value["segments"] == [
             %{
               "start" => 0.0,
               "end" => 4.2,
               "speaker" => "narrator",
               "text" => "On Saturday the grandstands were empty."
             },
             %{
               "start" => 4.2,
               "end" => 12.5,
               "speaker" => "narrator",
               "text" => "The reason for caution lay to the east."
             }
           ]

    assert value["source"] =~ "synthetic voice"
    assert PluginShapes.validate(:transcript, value, %{"max_segments" => 200}) == :ok
  end

  test "every recorded chapter's cues make a valid transcript" do
    cues = "data/narration/cues.json" |> File.read!() |> Jason.decode!()

    for {file, chapter_cues} <- cues do
      value = Transcript.from_cues(chapter_cues, "/audio/narration/" <> file)

      assert PluginShapes.validate(:transcript, value, %{"max_segments" => 200}) == :ok
      assert List.last(value["segments"])["end"] <= chapter_cues["duration"]
    end
  end

  test "refuses cues that overlap or have no text" do
    overlapping = put_in(@cues, ["cues", Access.at(1), "start"], 3.0)
    blank = put_in(@cues, ["cues", Access.at(0), "text"], "  ")

    assert_raise ArgumentError, ~r/overlap/, fn -> Transcript.from_cues(overlapping, "/a.mp3") end
    assert_raise ArgumentError, ~r/text/, fn -> Transcript.from_cues(blank, "/a.mp3") end
  end
end

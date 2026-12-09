defmodule TyphoonSaturdayWeb.StoryViewTest do
  use ExUnit.Case, async: true

  alias TyphoonSaturday.Content
  alias TyphoonSaturdayWeb.StoryView

  setup_all do
    %{view: StoryView.build(Content.story())}
  end

  test "splits each paragraph into text and figures", %{view: view} do
    [_first, _second, saturday | _] = view.chapters
    [_lead, yokkaichi | _] = saturday.lead ++ saturday.rest

    assert [
             %{kind: :text},
             %{kind: :figure, value: "88.5", unit: "mm", us: "3.48 in"},
             %{kind: :text},
             %{kind: :figure, value: "18.5", unit: "m/s"},
             %{kind: :text}
           ] = yokkaichi
  end

  test "gives each chapter its camera as JSON for the browser", %{view: view} do
    [first | _] = view.chapters

    assert %{"center" => [_, _], "zoom" => _, "mode" => _} = Jason.decode!(first.camera)
    assert %{"center" => [_, _], "zoom" => _} = Jason.decode!(view.cover.camera)
  end

  test "writes a narration's length and its cues for the transcript", %{view: view} do
    [first | _] = view.chapters

    assert %{media_url: "/audio/narration/01.mp3", length: "0:29", cues: [cue | _]} =
             first.narration

    assert %{start: "0.0", end: "7.9", text: "In the first week" <> _} = cue
  end

  test "puts the story's first notice on the cover", %{view: view} do
    assert view.cover.notice |> Enum.map_join(& &1.text) =~ "Unofficial."
  end

  test "rules the race weekend, Saturday struck", %{view: view} do
    assert Enum.map(view.days, &{&1.label, &1.struck}) == [
             {"Thu 10", false},
             {"Fri 11", false},
             {"Sat 12", true},
             {"Sun 13", false}
           ]
  end
end

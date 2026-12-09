defmodule TyphoonSaturday.Content.MapperTest do
  use ExUnit.Case, async: true

  import TyphoonSaturday.ContentContract

  alias TyphoonSaturday.CMS.Seed
  alias TyphoonSaturday.Content.Mapper
  alias TyphoonSaturday.Content.Snapshot

  setup_all do
    %{entries: Snapshot.from_seed(Seed.entries())["entries"]}
  end

  defp update_entry(entries, type, key, fun) do
    Map.update!(entries, type, fn list ->
      Enum.map(list, fn
        %{"data" => %{"key" => ^key}} = e -> fun.(e)
        e -> e
      end)
    end)
  end

  defp put_data(entries, type, key, field, value),
    do: update_entry(entries, type, key, &put_in(&1, ["data", field], value))

  test "drops the renderer's placeholder tokens from every string", %{entries: entries} do
    token = "$PAGE_PARAMS_JS_PLACEHOLDER"

    entries =
      entries
      |> put_data("story", "story", "title", "Before #{token} after")
      |> put_data("timeline_event", hd(entries["timeline_event"])["data"]["key"], "text", [
        "x _PLACEHOLDER_PLACEHOLDER y"
      ])

    assert {:ok, bundle} = Mapper.bundle(entries)
    assert bundle.story.title == "Before $PAGE_PARAMS_JS after"
    refute inspect(bundle, limit: :infinity, printable_limit: :infinity) =~ "_PLACEHOLDER"
  end

  test "maps the CMS's entries to the story, in chapter order", %{entries: entries} do
    assert {:ok, bundle} = Mapper.bundle(entries)
    story = bundle.story

    assert_valid_story(story)
    assert story.title == "The Weekend the Typhoon Took Saturday"
    assert Enum.map(story.chapters, & &1.id) |> hd() == "a-storm-the-size-of-a-country"
    assert length(hd(story.chapters).paragraphs) == 3
    assert Enum.any?(story.notices, &(&1 =~ "Unofficial"))

    assert %{name: "OpenStreetMap", url: "https://www.openstreetmap.org/copyright"} =
             hd(story.credits)

    sunday = Enum.find(story.chapters, &(&1.id == "sunday-10-am"))
    assert sunday.datasets == ["suzuka_circuit", "suzuka_lap_trace"]
    assert sunday.shots == ["start-finish", "slowest-point", "circuit-overview"]
    assert sunday.events == ["qualifying_and_race_2019"]
  end

  test "orders chapters by position, whatever order the CMS lists them in",
       %{entries: entries} do
    shuffled = Map.update!(entries, "chapter", &Enum.reverse/1)
    {:ok, bundle} = Mapper.bundle(shuffled)

    assert hd(bundle.story.chapters).id == "a-storm-the-size-of-a-country"
  end

  test "serves every dataset, the timeline, the shots, the narration and an index",
       %{entries: entries} do
    {:ok, %{datasets: datasets}} = Mapper.bundle(entries)

    for key <- ~w(hagibis_track_jtwc hakone_rain_10min suzuka_lap_trace closest_approach
                  timeline shots narration index) do
      assert %{body: body, etag: etag} = datasets[key], "missing #{key}"
      assert {:ok, _} = Jason.decode(body)
      assert etag =~ ~r/\A"[0-9a-f]{32}"\z/
    end

    hakone = Jason.decode!(datasets["hakone_rain_10min"].body)
    assert hakone["series"]["unit"] == "mm"
    refute Map.has_key?(hakone, "seed_hash")

    timeline = Jason.decode!(datasets["timeline"].body)
    assert length(timeline["events"]) == 12
    assert hd(timeline["events"])["key"] == "kanogawa_typhoon"

    narration = Jason.decode!(datasets["narration"].body)
    assert narration["chapters"]["friday-the-call"]["media_url"] == "/audio/narration/02.mp3"

    index = Jason.decode!(datasets["index"].body)

    assert %{"key" => "hakone_rain_10min", "url" => "/data/hakone_rain_10min.json"} =
             Enum.find(index["datasets"], &(&1["key"] == "hakone_rain_10min"))

    assert Enum.find(index["chapters"], &(&1["id"] == "sunday-10-am"))["shots"] != []
  end

  test "the same content always has the same ETag, changed content another",
       %{entries: entries} do
    {:ok, a} = Mapper.bundle(entries)
    {:ok, b} = Mapper.bundle(entries)
    {:ok, c} = Mapper.bundle(put_data(entries, "series", "hakone_rain_10min", "title", "Changed"))

    assert a.datasets["hakone_rain_10min"].etag == b.datasets["hakone_rain_10min"].etag
    refute a.datasets["hakone_rain_10min"].etag == c.datasets["hakone_rain_10min"].etag
  end

  test "gives each chapter its narration: the recording and its sentences",
       %{entries: entries} do
    {:ok, bundle} = Mapper.bundle(entries)
    [first | _] = bundle.story.chapters

    assert %{media_url: "/audio/narration/01.mp3", cues: [cue | _] = cues} = first.narration
    assert length(cues) == 6

    assert cue == %{
             start: 0.0,
             end: 7.9,
             text:
               "In the first week of October 2019, a tropical depression formed over the open Pacific, south of Wake Island."
           }

    assert Enum.all?(
             bundle.story.chapters,
             &match?(%{media_url: "/audio/narration/" <> _}, &1.narration)
           )
  end

  test "a chapter without narration has none", %{entries: entries} do
    {:ok, bundle} =
      Mapper.bundle(put_data(entries, "chapter", "friday-the-call", "narration", nil))

    assert Enum.find(bundle.story.chapters, &(&1.id == "friday-the-call")).narration == nil
  end

  test "ignores relations to entries that are not published", %{entries: entries} do
    entries = Map.update!(entries, "lap", fn _ -> [] end)
    {:ok, bundle} = Mapper.bundle(entries)

    sunday = Enum.find(bundle.story.chapters, &(&1.id == "sunday-10-am"))
    assert sunday.datasets == ["suzuka_circuit"]
  end

  describe "refuses content that would be unsafe or broken on the page" do
    test "an accent that is not a #rrggbb color", %{entries: entries} do
      bad = put_data(entries, "chapter", "friday-the-call", "accent", "red; background: url(x)")
      assert {:error, message} = Mapper.bundle(bad)
      assert message =~ "friday-the-call"
      assert message =~ "accent"
    end

    test "a chapter key that is not a slug", %{entries: entries} do
      bad = put_data(entries, "chapter", "friday-the-call", "key", "friday\" onmouseover=\"x")
      assert {:error, message} = Mapper.bundle(bad)
      assert message =~ "key"
    end

    test "a camera out of range or of the wrong shape", %{entries: entries} do
      for camera <- [
            %{"center" => [500, 0], "zoom" => 3},
            %{"center" => [136.5, 34.8], "zoom" => 40},
            %{"center" => [136.5, 34.8], "zoom" => 3, "mode" => "teleport"},
            "fly to Suzuka"
          ] do
        bad = put_data(entries, "chapter", "friday-the-call", "camera", camera)
        assert {:error, message} = Mapper.bundle(bad), inspect(camera)
        assert message =~ "camera"
      end
    end

    test "a credit link that is not https", %{entries: entries} do
      [story] = entries["story"]
      credits = [%{"name" => "X", "credit" => "Y", "url" => "javascript:alert(1)"}]
      bad = %{entries | "story" => [put_in(story, ["data", "credits"], credits)]}

      assert {:error, message} = Mapper.bundle(bad)
      assert message =~ "url"
    end

    test "empty copy", %{entries: entries} do
      bad = put_data(entries, "chapter", "friday-the-call", "body", "  \n\n ")
      assert {:error, message} = Mapper.bundle(bad)
      assert message =~ "body"
    end

    test "a dataset key that cannot be a file name", %{entries: entries} do
      bad = put_data(entries, "series", "hakone_rain_10min", "key", "../secrets")
      assert {:error, message} = Mapper.bundle(bad)
      assert message =~ "key"
    end

    test "narration from anywhere but the site or https, or with broken cues",
         %{entries: entries} do
      [friday] = Enum.filter(entries["chapter"], &(&1["data"]["key"] == "friday-the-call"))
      transcript = friday["data"]["narration"]

      for narration <- [
            %{transcript | "media_url" => "javascript:alert(1)"},
            %{transcript | "media_url" => "//evil.example/a.mp3"},
            %{transcript | "segments" => [%{"start" => 3, "end" => 1, "text" => "Backwards."}]},
            %{transcript | "segments" => [%{"start" => 0, "end" => 1, "text" => " "}]},
            "02.mp3"
          ] do
        bad = put_data(entries, "chapter", "friday-the-call", "narration", narration)
        assert {:error, message} = Mapper.bundle(bad), inspect(narration)
        assert message =~ "narration of chapter friday-the-call"
      end
    end

    test "no story at all", %{entries: entries} do
      assert {:error, message} = Mapper.bundle(Map.put(entries, "story", []))
      assert message =~ "story"
    end
  end

  test "clamps a camera move longer than the page allows", %{entries: entries} do
    camera = %{"center" => [136.5, 34.8], "zoom" => 9, "duration_ms" => 18_000}

    {:ok, bundle} =
      Mapper.bundle(put_data(entries, "chapter", "friday-the-call", "camera", camera))

    friday = Enum.find(bundle.story.chapters, &(&1.id == "friday-the-call"))

    assert friday.camera == %{
             "center" => [136.5, 34.8],
             "zoom" => 9,
             "pitch" => 0,
             "bearing" => 0,
             "duration_ms" => 10_000,
             "mode" => "fly"
           }
  end
end

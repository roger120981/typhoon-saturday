defmodule TyphoonSaturday.ContentContract do
  @moduledoc """
  Assertions that the story of any `TyphoonSaturday.Content` adapter must pass,
  so the fixture and a CMS-backed adapter are held to the same contract.
  """

  import ExUnit.Assertions

  alias TyphoonSaturday.Content.Chapter
  alias TyphoonSaturday.Content.Story

  @chapter_count 7
  @camera_keys ~w(bearing center duration_ms mode pitch zoom)
  @modes ~w(fly ease jump)
  @slug ~r/\A[a-z0-9]+(-[a-z0-9]+)*\z/
  @hex_color ~r/\A#[0-9a-fA-F]{6}\z/
  @key ~r/\A[a-z0-9]+([_-][a-z0-9]+)*\z/

  def assert_valid_story(story) do
    assert is_struct(story, Story)
    assert_text(story.title, "story title")
    assert_text(story.dek, "story dek")
    assert is_nil(story.byline) or is_binary(story.byline)
    assert is_list(story.notices) and Enum.all?(story.notices, &is_binary/1)

    for credit <- story.credits do
      assert_text(credit.name, "credit name")
      assert_text(credit.credit, "credit line of #{credit.name}")
      assert is_nil(credit.url) or credit.url =~ ~r{\Ahttps://}, "credit URL of #{credit.name}"
    end

    assert length(story.chapters) == @chapter_count,
           "expected #{@chapter_count} chapters, got #{length(story.chapters)}"

    ids = Enum.map(story.chapters, & &1.id)
    assert ids == Enum.uniq(ids), "chapter ids must be unique, got #{inspect(ids)}"

    Enum.each(story.chapters, &assert_valid_chapter/1)
  end

  def assert_valid_chapter(chapter) do
    assert is_struct(chapter, Chapter)
    assert is_binary(chapter.id) and chapter.id =~ @slug, "bad chapter id #{inspect(chapter.id)}"
    assert_text(chapter.title, "title of #{chapter.id}")

    assert is_list(chapter.paragraphs) and length(chapter.paragraphs) in 1..12,
           "#{chapter.id} must have 1 to 12 paragraphs"

    for paragraph <- chapter.paragraphs, do: assert_text(paragraph, "paragraph of #{chapter.id}")

    for {list, label} <- [
          {chapter.datasets, "datasets"},
          {chapter.events, "events"},
          {chapter.shots, "shots"}
        ] do
      assert is_list(list) and Enum.all?(list, &(is_binary(&1) and &1 =~ @key)),
             "#{label} of #{chapter.id} must be a list of keys, got #{inspect(list)}"
    end

    assert is_binary(chapter.accent) and chapter.accent =~ @hex_color,
           "accent of #{chapter.id} must be a #rrggbb color, got #{inspect(chapter.accent)}"

    assert_valid_camera(chapter.camera, chapter.id)
  end

  def assert_valid_camera(camera, id) do
    assert is_map(camera), "camera of #{id} must be a map"
    assert camera |> Map.keys() |> Enum.sort() == @camera_keys, "camera keys of #{id}"

    assert [lng, lat] = camera["center"]
    assert_in_range(lng, -180, 180, "longitude of #{id}")
    assert_in_range(lat, -90, 90, "latitude of #{id}")
    assert_in_range(camera["zoom"], 0, 22, "zoom of #{id}")
    assert_in_range(camera["pitch"], 0, 85, "pitch of #{id}")
    assert_in_range(camera["bearing"], -180, 180, "bearing of #{id}")

    assert is_integer(camera["duration_ms"]) and camera["duration_ms"] in 0..10_000,
           "duration_ms of #{id} must be an integer from 0 to 10000"

    assert camera["mode"] in @modes, "mode of #{id} must be one of #{inspect(@modes)}"
  end

  defp assert_text(value, label) do
    assert is_binary(value) and String.trim(value) != "", "#{label} must be non-empty text"
  end

  defp assert_in_range(value, min, max, label) do
    assert is_number(value) and value >= min and value <= max,
           "#{label} must be a number from #{min} to #{max}, got #{inspect(value)}"
  end
end

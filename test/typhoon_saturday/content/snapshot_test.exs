defmodule TyphoonSaturday.Content.SnapshotTest do
  use ExUnit.Case, async: true

  import TyphoonSaturday.ContentContract

  alias TyphoonSaturday.CMS.Seed
  alias TyphoonSaturday.Content
  alias TyphoonSaturday.Content.Snapshot

  test "implements the content behaviour" do
    behaviours = Snapshot.module_info(:attributes) |> Keyword.get_values(:behaviour)
    assert [Content] in behaviours
  end

  test "its story satisfies the content contract" do
    assert_valid_story(Snapshot.story())
  end

  test "is the adapter the content boundary reads from outside production" do
    assert Content.story() == Snapshot.story()
    assert {:ok, %{key: "timeline"}} = Content.dataset("timeline")
  end

  test "serves datasets by key" do
    assert {:ok, dataset} = Snapshot.dataset("tategahana_water_level")
    assert Jason.decode!(dataset.body)["series"]["unit"] == "m"
    assert Snapshot.dataset("missing") == :error
  end

  test "a snapshot taken from the seed is the current seed; run mix cms.snapshot after changing it" do
    snapshot = File.read!(Snapshot.path())

    # A snapshot taken from the CMS (--from-cms) holds the editors' version instead.
    if Jason.decode!(snapshot)["source"] == "seed" do
      assert snapshot == Snapshot.encode(Snapshot.from_seed(Seed.entries()))
    end
  end

  test "is shaped like the CMS's answers and holds no key" do
    snapshot = File.read!(Snapshot.path())
    decoded = Jason.decode!(snapshot)

    assert decoded["format"] == 1

    # Ids are "seed:..." in a snapshot built from the seed and the CMS's own
    # ids in one read back from the CMS.
    assert %{"id" => id, "status" => "published", "data" => _, "relations" => _} =
             hd(decoded["entries"]["chapter"])

    assert is_binary(id) and id != ""

    refute snapshot =~ ~r/cms_[0-9a-f]{8}/
  end
end

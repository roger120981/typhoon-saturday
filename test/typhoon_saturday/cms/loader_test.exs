defmodule TyphoonSaturday.CMS.LoaderTest do
  use ExUnit.Case, async: true

  alias TyphoonSaturday.CMS.Client
  alias TyphoonSaturday.CMS.Entry
  alias TyphoonSaturday.CMS.Loader
  alias TyphoonSaturday.CMS.Model
  alias TyphoonSaturday.CMS.Seed
  alias TyphoonSaturday.FakeCMS

  setup_all do
    %{entries: Seed.entries()}
  end

  setup do
    test = self()
    fake = FakeCMS.start()

    client = fn key, opts ->
      Client.new(
        "https://cms.test",
        key,
        [
          req_options: [plug: FakeCMS.plug(fake)],
          sleep: fn ms -> send(test, {:slept, ms}) end
        ] ++ opts
      )
    end

    %{fake: fake, client: client, say: fn line -> send(test, {:said, line}) end}
  end

  defp writes(fake), do: Enum.reject(FakeCMS.requests(fake), &match?({"GET", _}, &1))

  test "loads the model and every entry into an empty CMS, published",
       %{fake: fake, client: client, entries: entries, say: say} do
    assert {:ok, report} = Loader.run(client.("cms_admin_test", []), entries: entries, say: say)

    assert Map.keys(FakeCMS.types(fake)) |> Enum.sort() == Enum.sort(Model.api_ids())
    assert report.schema.create_types == 8

    for {type, count} <- Enum.frequencies_by(entries, & &1.type) do
      stored = FakeCMS.entries(fake, type)
      assert length(stored) == count
      assert Enum.all?(stored, &(&1["status"] == "published"))
      assert report.entries[type].create == count
    end

    [lap] = FakeCMS.entries(fake, "lap")
    sunday = Enum.find(FakeCMS.entries(fake, "chapter"), &(&1["data"]["key"] == "sunday-10-am"))
    assert sunday["relations"]["lap"] == [lap["id"]]
    assert length(sunday["relations"]["shots"]) == 3
  end

  test "a second run writes nothing", %{fake: fake, client: client, entries: entries, say: say} do
    {:ok, _} = Loader.run(client.("cms_admin_test", []), entries: entries, say: say)
    FakeCMS.reset_requests(fake)

    assert {:ok, report} = Loader.run(client.("cms_write_test", []), entries: entries, say: say)

    assert writes(fake) == []
    assert report.entries["chapter"].skip == 7
    assert report.schema.create_fields == 0
  end

  test "updates only the entries whose seed changed, and leaves admin edits of others alone",
       %{fake: fake, client: client, entries: entries, say: say} do
    {:ok, _} = Loader.run(client.("cms_admin_test", []), entries: entries, say: say)

    [other | _] = FakeCMS.entries(fake, "shot")
    FakeCMS.edit(fake, other["id"], %{"note" => "Edited in the admin."})
    FakeCMS.reset_requests(fake)

    changed =
      Enum.map(entries, fn
        %Entry{type: "chapter", key: "friday-the-call"} = e ->
          Entry.with_hash(%{e | data: Map.put(e.data, "title", "Friday: the decision")})

        e ->
          e
      end)

    assert {:ok, report} = Loader.run(client.("cms_write_test", []), entries: changed, say: say)

    assert [{"PATCH", "/api/v1/content-types/chapter/entries/" <> _}] = writes(fake)
    assert report.entries["chapter"].update == 1

    friday =
      Enum.find(FakeCMS.entries(fake, "chapter"), &(&1["data"]["key"] == "friday-the-call"))

    assert friday["data"]["title"] == "Friday: the decision"
    assert friday["status"] == "published"

    assert Enum.find(FakeCMS.entries(fake, "shot"), &(&1["id"] == other["id"]))["data"]["note"] ==
             "Edited in the admin."
  end

  test "stops and names the admin scope when the model is missing and the key cannot create it",
       %{fake: fake, client: client, entries: entries, say: say} do
    assert {:error, message} =
             Loader.run(client.("cms_write_test", []), entries: entries, say: say)

    assert message =~ "admin scope"
    assert FakeCMS.entries(fake, "chapter") == []
  end

  test "a dry run against the CMS plans without writing",
       %{fake: fake, client: client, entries: entries, say: say} do
    assert {:ok, report} =
             Loader.run(client.("cms_read_test", []), entries: entries, dry_run: true, say: say)

    assert writes(fake) == []
    assert report.schema.create_types == 8
    assert report.entries["series"].create == 7
  end

  test "refuses an entry over the CMS's size cap before sending anything",
       %{fake: fake, client: client, entries: entries, say: say} do
    huge = %Entry{
      type: "series",
      key: "huge",
      data: %{"key" => "huge", "notes" => [String.duplicate("x", 1_000_001)]}
    }

    assert {:error, message} =
             Loader.run(client.("cms_admin_test", []), entries: entries ++ [huge], say: say)

    assert message =~ "series huge"
    assert message =~ "1000000"
    assert FakeCMS.requests(fake) == []
  end

  test "backs off when rate limited and still finishes", %{entries: entries, say: say} do
    fake = FakeCMS.start(throttle: 25)
    test = self()

    client =
      Client.new("https://cms.test", "cms_admin_test",
        req_options: [plug: FakeCMS.plug(fake)],
        sleep: fn ms -> send(test, {:slept, ms}) end
      )

    assert {:ok, _} = Loader.run(client, entries: entries, say: say)
    assert_received {:slept, 1000}
    assert length(FakeCMS.entries(fake, "chapter")) == 7
  end

  test "never prints the key", %{client: client, entries: entries, say: say} do
    {:ok, _} = Loader.run(client.("cms_admin_test", []), entries: entries, say: say)
    {:error, message} = Loader.run(client.("cms_read_test", []), entries: entries, say: say)

    said = collect_said()
    refute Enum.any?([message | said], &(&1 =~ "cms_admin_test" or &1 =~ "cms_read_test"))
    assert said != []
  end

  test "plans offline when no CMS is given", %{entries: entries} do
    report = Loader.plan_offline(entries)

    assert report.schema.create_types == 8
    assert report.entries["timeline_event"].create == 12
    assert {"lap", "suzuka_lap_trace", bytes} = report.largest
    assert bytes < 1_000_000
  end

  defp collect_said(acc \\ []) do
    receive do
      {:said, line} -> collect_said([line | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end
end

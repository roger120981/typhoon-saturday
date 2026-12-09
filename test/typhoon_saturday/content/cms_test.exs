defmodule TyphoonSaturday.Content.CMSTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  require Logger

  alias TyphoonSaturday.CMS.Client
  alias TyphoonSaturday.CMS.Loader
  alias TyphoonSaturday.CMS.Seed
  alias TyphoonSaturday.Content
  alias TyphoonSaturday.Content.CMS
  alias TyphoonSaturday.Content.CMS.Cache
  alias TyphoonSaturday.Content.Snapshot
  alias TyphoonSaturday.FakeCMS

  defp retitled(title) do
    bundle = Snapshot.bundle()
    %{bundle | story: %{bundle.story | title: title}}
  end

  # A fetch function that reports each call and answers from a queue.
  defp scripted(answers) do
    test = self()
    {:ok, queue} = Agent.start_link(fn -> answers end)

    fn ->
      send(test, :fetched)

      Agent.get_and_update(queue, fn
        [answer] -> {answer, [answer]}
        [answer | rest] -> {answer, rest}
      end)
    end
  end

  defp start_cache(opts) do
    name = :"cache_#{System.unique_integer([:positive])}"
    start_supervised!({Cache, [name: name, debounce_ms: 0, min_interval_ms: 0] ++ opts})
    name
  end

  defp await_fetch, do: assert_receive(:fetched, 1000)

  defp await_title(name, title, tries \\ 50) do
    cond do
      Cache.story(name).title == title -> :ok
      tries == 0 -> flunk("title never became #{inspect(title)}")
      true -> Process.sleep(10) && await_title(name, title, tries - 1)
    end
  end

  test "implements the content behaviour" do
    behaviours = CMS.module_info(:attributes) |> Keyword.get_values(:behaviour)
    assert [Content] in behaviours
  end

  test "serves the snapshot until the CMS answers, then the CMS's content" do
    name = start_cache(fetch: scripted([{:ok, retitled("From the CMS")}]), ttl_ms: 60_000)

    await_fetch()
    await_title(name, "From the CMS")
    assert {:ok, %{key: "timeline"}} = Cache.dataset(name, "timeline")
  end

  test "keeps the last good content when the CMS fails, and tries again" do
    log =
      capture_log(fn ->
        name =
          start_cache(
            fetch:
              scripted([{:ok, retitled("Good")}, {:error, "CMS down"}, {:ok, retitled("Back")}]),
            ttl_ms: 0,
            retry_ms: 20
          )

        await_fetch()
        await_title(name, "Good")

        # Stale on every read (ttl 0): this read starts the failing fetch.
        assert Cache.story(name).title == "Good"
        await_fetch()
        assert Cache.story(name).title == "Good"

        await_fetch()
        await_title(name, "Back")
      end)

    assert log =~ "CMS down"
  end

  test "keeps the snapshot when the CMS's content is invalid" do
    log =
      capture_log(fn ->
        name =
          start_cache(
            fetch: scripted([{:error, "chapter x: accent must be a #rrggbb color"}]),
            ttl_ms: 60_000,
            retry_ms: 60_000
          )

        await_fetch()
        # The fetch result reaches the cache after the fetch itself reports back:
        # wait for the cache to handle it, then for the log line to be written.
        Process.sleep(100)
        :sys.get_state(name)
        Logger.flush()
        assert Cache.story(name) == Snapshot.story()
      end)

    assert log =~ "accent"
  end

  test "refreshes on request, once for a burst of requests" do
    name =
      start_cache(
        fetch: scripted([{:ok, retitled("One")}, {:ok, retitled("Two")}]),
        ttl_ms: 60_000,
        debounce_ms: 30
      )

    await_fetch()
    await_title(name, "One")

    for _ <- 1..5, do: Cache.refresh(name)

    await_fetch()
    await_title(name, "Two")
    refute_receive :fetched, 100
  end

  test "fetches the published story from the CMS with a read key" do
    fake = FakeCMS.start()
    plug = [req_options: [plug: FakeCMS.plug(fake)], sleep: fn _ -> :ok end]

    {:ok, _} =
      Loader.run(Client.new("https://cms.test", "cms_admin_test", plug),
        entries: Seed.entries(),
        say: fn _ -> :ok end
      )

    assert {:ok, bundle} = CMS.fetch(Client.new("https://cms.test", "cms_read_test", plug))

    assert bundle.story == Snapshot.story()

    assert bundle.datasets["hakone_rain_10min"].body ==
             Snapshot.bundle().datasets["hakone_rain_10min"].body
  end

  test "reports a CMS error as an error, never with the key" do
    fake = FakeCMS.start()
    plug = [req_options: [plug: FakeCMS.plug(fake)], sleep: fn _ -> :ok end, max_retries: 0]

    assert {:error, message} = CMS.fetch(Client.new("https://cms.test", "cms_read_test", plug))
    assert message =~ "404"
    refute message =~ "cms_read_test"
  end
end

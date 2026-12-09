defmodule Mix.Tasks.Cms.LoadTest do
  use ExUnit.Case, async: false

  alias Mix.Tasks.Cms.Load
  alias TyphoonSaturday.FakeCMS

  setup do
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)

    fake = FakeCMS.start()

    %{
      fake: fake,
      client_opts: [req_options: [plug: FakeCMS.plug(fake)], sleep: fn _ms -> :ok end]
    }
  end

  defp output do
    Stream.repeatedly(fn ->
      receive do
        {:mix_shell, :info, [line]} -> line
        {:mix_shell, :error, [line]} -> line
      after
        0 -> nil
      end
    end)
    |> Enum.take_while(& &1)
    |> Enum.join("\n")
  end

  test "--dry-run without a CMS prints the plan for an empty one" do
    Load.main(["--dry-run"], %{}, [])
    out = output()

    assert out =~ "No CMS_URL"
    assert out =~ "create 8 content types"
    assert out =~ ~r/chapter\s+7 entries: 7 create/
    assert out =~ ~r/timeline_event\s+12 entries/
    assert out =~ "Largest entry: lap suzuka_lap_trace"
  end

  test "--dry-run with a CMS plans against it and writes nothing", %{
    fake: fake,
    client_opts: opts
  } do
    env = %{"CMS_URL" => "https://cms.test", "CMS_WRITE_KEY" => "cms_write_test"}
    Load.main(["--dry-run"], env, opts)

    assert Enum.all?(FakeCMS.requests(fake), &match?({"GET", _}, &1))
    assert output() =~ "would create 8 content types"
  end

  test "loads into the CMS without ever printing the key", %{fake: fake, client_opts: opts} do
    env = %{"CMS_URL" => "https://cms.test", "CMS_WRITE_KEY" => "cms_admin_test"}
    Load.main([], env, opts)

    out = output()
    assert length(FakeCMS.entries(fake, "chapter")) == 7
    assert out =~ "cms.test"
    refute out =~ "cms_admin_test"
  end

  test "refuses to load without the CMS's URL and a write key" do
    assert_raise Mix.Error, ~r/CMS_URL and CMS_WRITE_KEY/, fn -> Load.main([], %{}, []) end

    assert_raise Mix.Error, ~r/CMS_WRITE_KEY/, fn ->
      Load.main([], %{"CMS_URL" => "https://cms.test"}, [])
    end
  end

  test "stops with the CMS's reason when the load fails", %{client_opts: opts} do
    env = %{"CMS_URL" => "https://cms.test", "CMS_WRITE_KEY" => "cms_read_test"}

    error = assert_raise Mix.Error, fn -> Load.main([], env, opts) end
    assert error.message =~ "admin scope"
    refute error.message =~ "cms_read_test"
  end
end

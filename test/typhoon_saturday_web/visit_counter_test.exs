defmodule TyphoonSaturdayWeb.VisitCounterTest do
  # Changes the application's environment, so not async.
  use TyphoonSaturdayWeb.ConnCase, async: false

  alias TyphoonSaturdayWeb.VisitCounter

  @script_url "https://counter.example.org/script.js"
  @website_id "00000000-0000-4000-8000-000000000000"

  describe "script/1" do
    test "gives the script's URL and the site's ID when both are configured" do
      assert VisitCounter.script(script_url: @script_url, website_id: @website_id) ==
               %{src: @script_url, website_id: @website_id}
    end

    test "gives nothing when either is missing or blank" do
      assert VisitCounter.script([]) == nil
      assert VisitCounter.script(script_url: @script_url) == nil
      assert VisitCounter.script(website_id: @website_id) == nil
      assert VisitCounter.script(script_url: "", website_id: @website_id) == nil
      assert VisitCounter.script(script_url: @script_url, website_id: "") == nil
    end
  end

  describe "config/runtime.exs" do
    setup do
      previous =
        for name <- ~w(UMAMI_SCRIPT_URL UMAMI_WEBSITE_ID), do: {name, System.get_env(name)}

      on_exit(fn ->
        for {name, value} <- previous,
            do: if(value, do: System.put_env(name, value), else: System.delete_env(name))
      end)
    end

    defp runtime_counter do
      "config/runtime.exs"
      |> Config.Reader.read!(env: :dev)
      |> get_in([:typhoon_saturday, :visit_counter])
    end

    test "configures the counter from UMAMI_SCRIPT_URL and UMAMI_WEBSITE_ID" do
      System.put_env("UMAMI_SCRIPT_URL", @script_url)
      System.put_env("UMAMI_WEBSITE_ID", @website_id)

      assert runtime_counter() == [script_url: @script_url, website_id: @website_id]
    end

    test "configures no counter when either is unset" do
      System.put_env("UMAMI_SCRIPT_URL", @script_url)
      System.delete_env("UMAMI_WEBSITE_ID")
      assert runtime_counter() == nil

      System.delete_env("UMAMI_SCRIPT_URL")
      System.put_env("UMAMI_WEBSITE_ID", @website_id)
      assert runtime_counter() == nil
    end
  end

  describe "the page's head" do
    setup do
      previous = Application.get_env(:typhoon_saturday, :visit_counter)

      on_exit(fn ->
        if previous,
          do: Application.put_env(:typhoon_saturday, :visit_counter, previous),
          else: Application.delete_env(:typhoon_saturday, :visit_counter)
      end)
    end

    test "loads the counter's script, deferred, with the page's nonce, when it is configured",
         %{conn: conn} do
      Application.put_env(:typhoon_saturday, :visit_counter,
        script_url: @script_url,
        website_id: @website_id
      )

      conn = get(conn, "/")
      [head] = Regex.run(~r{<head>.*</head>}s, html_response(conn, 200))
      [policy] = get_resp_header(conn, "content-security-policy")
      [nonce] = Regex.run(~r{'nonce-([^']+)'}, policy, capture: :all_but_first)

      assert head =~
               ~s(<script nonce="#{nonce}" defer src="#{@script_url}" data-website-id="#{@website_id}"></script>)
    end

    test "loads no counter when none is configured", %{conn: conn} do
      Application.delete_env(:typhoon_saturday, :visit_counter)

      html = conn |> get("/") |> html_response(200)

      refute html =~ "data-website-id"
    end
  end
end
